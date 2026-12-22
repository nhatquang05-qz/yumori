"""Generate two unsigned measurement presets in an isolated Yumori staging copy only."""
from pathlib import Path
import argparse, hashlib, re, runpy, os, stat, tempfile, zipfile

def linked(path):
    return path.is_symlink() or bool(getattr(path.lstat(),'st_file_attributes',0)
                                     & stat.FILE_ATTRIBUTE_REPARSE_POINT)

from native_575 import verify_elf

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--stage',type=Path,required=True)
    p.add_argument('--template',type=Path,required=True)
    a=p.parse_args()
    root=a.stage.resolve()
    if not (root/'.yumori-measure-stage').is_file() or not (root/'project.godot').is_file():
        raise SystemExit('Missing staging marker or project.godot')
    if any((d/'.git').exists() for d in (root,*root.parents)) or (root/'android').exists():
        raise SystemExit('Use a standalone copy outside Git without an existing android directory')
    for path in (a.stage.absolute(),*a.stage.absolute().parents):
        if linked(path): raise SystemExit('Linked staging path: '+str(path))
    for path in root.rglob('*'):
        if linked(path) or (path.is_file() and path.stat().st_nlink!=1):
            raise SystemExit('Linked staging content: '+str(path))
    target=root/'android/yumori_measure575'
    cfg=root/'export_presets.cfg'
    if target.exists() or cfg.is_symlink():
        raise SystemExit('Existing template or linked config. Use a fresh staging copy.')
    old=cfg.read_text('utf-8-sig')
    if 'Yumori Measure ' in old:
        raise SystemExit('Measurement presets already present')
    groups=re.split(r'(?m)(?=^\[preset\.\d+\]\s*$)', old)
    index=max(int(n) for n in re.findall(r'(?m)^\[preset\.(\d+)\]',old))+1
    out=old.rstrip()
    for i,(original,tag) in enumerate([('Android AdMob Test','Control'),('Android AdMob Test D5.7.1 Size','Size')]):
        matches=[s for s in groups if ('name="'+original+'"') in s.splitlines()]
        if len(matches)!=1:
            raise SystemExit('Expected one preset '+original)
        s=re.sub(r'(?m)^\[preset\.\d+', '[preset.'+str(index+i),matches[0].strip())
        edits={'name':'"Yumori Measure '+tag+'"','runnable':'false','custom_features':'"yumori_measure575"',
               'export_path':'"builds/android/D575-'+tag+'.aab"',
               'gradle_build/gradle_build_directory':'"res://android/yumori_measure575"',
               'gradle_build/export_format':'1','package/signed':'false',
               'package/unique_name':'"com.yumori.resort.measure575"','package/name':'"Yumori Measure"'}
        for k,v in edits.items():
            s,n=re.subn('(?m)^'+re.escape(k)+'=.*$',k+'='+v,s)
            if n!=1: raise SystemExit('Bad field '+k)
        s=re.sub(r'(?m)^(keystore/[^=]+)=.*$',r'\1=""',s)
        if 'gradle_build/use_gradle_build=true' not in s: raise SystemExit('Gradle disabled')
        out+='\n\n'+s
    # android_source.zip from the verified standard 4.5.2-stable TPZ.
    with a.template.open('rb') as src:
        if hashlib.file_digest(src,'sha256').hexdigest() != 'd0983c66d9878dcddd4d38cd26e3c606c80aebe02f2b25f65860357baa4c985a':
            raise SystemExit('Wrong android_source.zip for 4.5.2.stable')
    with zipfile.ZipFile(a.template) as z:
        if not any(n.startswith('libs/release/') and n.endswith('.aar') for n in z.namelist()):
            raise SystemExit('Missing Godot release AAR')
        config=z.read('config.gradle').decode()
        if '28.1.13356709' not in config or '8.6.1' not in config:
            raise SystemExit('Expected official Godot 4.5.2 template. Verify release and checksum.')
    verify_elf(a.template)
    gen=runpy.run_path(str(root/'tools/yumori_admob/prepare.py'))['generate']
    target.parent.mkdir(parents=True,exist_ok=True)
    (root/'builds/android').mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        dest=Path(tmp)/'measure'
        gen(a.template,dest)
        (dest/'.build_version').write_text('4.5.2.stable',encoding='utf-8')
        gradle=dest/'build/build.gradle'
        s=gradle.read_text('utf-8')
        for k,v in [("debugImplementation 'com.google.android.gms:play-services-ads:", "releaseImplementation 'com.google.android.gms:play-services-ads:"),("v.buildType != 'debug'","v.buildType != 'release'")]:
            if s.count(k)!=1: raise SystemExit('Gradle source drift: '+k)
            s=s.replace(k,v)
        gradle.write_text(s,'utf-8')
        dest.rename(target)
    temp=cfg.with_suffix('.cfg.575.tmp')
    with temp.open('x',encoding='utf-8',newline='\n') as f: f.write(out+'\n')
    os.replace(temp,cfg)
    print('Prepared Yumori Measure Control and Yumori Measure Size, unsigned, isolated template.')
if __name__=='__main__': main()
