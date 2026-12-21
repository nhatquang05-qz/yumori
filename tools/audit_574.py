"""Inspect AAB payload and native ELF LOAD headers. Does not estimate Play delivery."""
import argparse, csv, hashlib, json, re, struct, zipfile
from pathlib import Path
from collections import Counter
from configparser import ConfigParser

def elf(blob):
    if blob[:4]!=b'\x7fELF' or blob[4:6]!=b'\x02\x01':
        return {'status':'UNKNOWN','reason':'expected ELF64 little endian'}
    offset=struct.unpack_from('<Q',blob,32)[0]
    stride,count=struct.unpack_from('<HH',blob,54)
    if stride<56 or offset+stride*count>len(blob):
        return {'status':'UNKNOWN','reason':'unsupported program header table'}
    loads=[]; relro=[]
    for i in range(count):
        kind,flags,off,va,pa,fs,ms,align=struct.unpack_from('<II6Q',blob,offset+i*stride)
        if kind==1: loads.append({'offset':off,'vaddr':va,'align':align,'congruent':(va-off)%16384==0})
        if kind==0x6474e552: relro.append({'offset':off,'vaddr':va,'mem_size':ms})
    ok=bool(loads) and all(t['align']>=16384 and t['congruent'] for t in loads)
    return {'status':'PASS' if ok else 'CHECK','load_segments':loads,'gnu_relro':relro}

def scan(path):
    entries={}; sizes=Counter(); native={}; modules=Counter()
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            name=info.filename
            if info.is_dir(): continue
            if name in entries: raise ValueError('duplicate '+name)
            payload=z.read(info)
            typ='textures' if name.endswith('.ctex') else 'native' if name.endswith('.so') else 'dex' if name.endswith('.dex') else 'other'
            if typ=='native': native[name]=elf(payload)
            sizes[typ]+=info.compress_size
            modules[name.split('/')[0]]+=info.compress_size
            entries[name]=(hashlib.sha256(payload).hexdigest(),info.compress_size)
    if 'BundleConfig.pb' not in entries or 'base/manifest/AndroidManifest.xml' not in entries:
        raise ValueError('not an Android App Bundle')
    total=path.stat().st_size
    with path.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
    return dict(bytes=total,sha256=digest,zip_payload=sizes,zip_overhead=total-sum(sizes.values()),
                module_zip_bytes=modules,elf_load_16k=native,texture_count=sum(n.endswith('.ctex') for n in entries)),entries

def main():
    p=argparse.ArgumentParser()
    p.add_argument('control',type=Path);p.add_argument('size',type=Path)
    p.add_argument('--stage',required=True,type=Path);p.add_argument('--out',required=True,type=Path)
    args=p.parse_args()
    cfg=ConfigParser(interpolation=None,strict=False)
    cfg.read(args.stage/'export_presets.cfg',encoding='utf-8-sig')
    def filters(tag):
        sec=next(s for s in cfg.values() if s.get('name')=='"Yumori Measure '+tag+'"')
        return {v.strip() for v in sec['exclude_filter'].strip('"').split(',')}
    allowed=filters('Size')-filters('Control')
    with (args.stage/'docs/D5.6.6.2-assets.csv').open(encoding='utf-8-sig',newline='') as f:
        lookup={row['apk_path']:row['source'] for row in csv.DictReader(f)}
    c,a=scan(args.control);s,b=scan(args.size)
    # Godot compiles scenes under hashed names. Resolve the exact binary
    # referenced by the control's remap, including the asset-pack prefix.
    scenes={}
    with zipfile.ZipFile(args.control) as z:
        for n in a:
            prefix,sep,path=n.partition('/assets/')
            if not sep or not path.endswith('.tscn.remap') or path[:-6] not in allowed:
                continue
            m=re.search(r'(?m)^path="res://([^"]+\.scn)"',z.read(n).decode('utf-8'))
            if not m or prefix+sep+m[1] not in a:
                raise ValueError('Missing compiled scene for '+n)
            scenes[prefix+sep+m[1]]=path[:-6]
    def source(n):
        if n in scenes:return scenes[n]
        path=n.partition('/assets/')[2]
        if not path:return ''
        if path.endswith(('.import','.remap')):return path.rsplit('.',1)[0]
        return lookup.get('assets/'+path,'')
    removed=sorted(a.keys()-b.keys())
    changed=sorted(n for n in a.keys() & b.keys() if a[n][0]!=b[n][0])
    output={'control':c,'size':s,'aab_bytes_saved':c['bytes']-s['bytes'],
            'saved_percent':100*(c['bytes']-s['bytes'])/c['bytes'],
            'compiled_scenes':scenes,
            'retained_texture_count':sum(n.endswith('.ctex') for n in a.keys() & b.keys()),
            'removed':[dict(entry=n,source=source(n),bytes=a[n][1]) for n in removed],
            'removed_unmapped_or_unexpected':[n for n in removed if source(n) not in allowed],
            'expected_source_not_observed':sorted(allowed-{source(n) for n in removed}),
            'added':sorted(b.keys()-a.keys()),'changed':changed,
            'retained_texture_changes':[n for n in changed if n.endswith('.ctex')],
            'largest_size_entries':[dict(entry=n,bytes=v[1]) for n,v in sorted(b.items(),key=lambda x:-x[1][1])[:25]]}
    args.out.write_text(json.dumps(output,indent=2,ensure_ascii=False),encoding='utf-8')
    print('AAB bytes:',c['bytes'],'->',s['bytes'],'Removed:',len(removed),'Changed:',len(changed))
    print('Inspect JSON for unmapped files, ELF status and SHA changes. Run bundletool separately.')
if __name__=='__main__':main()
