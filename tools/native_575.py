"""Check arm64 ELF PT_LOAD in Godot Android templates, AAR, APK, APKS or AAB.
This does not test runtime, ZIP page alignment or Play eligibility.
"""
import argparse, hashlib, io, json, struct, zipfile
from pathlib import Path

def inspect_elf(data, name):
    if data[:6]!=b'\x7fELF\x02\x01' or len(data)<64 or struct.unpack_from('<H',data,18)[0]!=183:
        raise ValueError('Not little-endian AArch64 ELF64: '+name)
    phoff=struct.unpack_from('<Q',data,32)[0]
    stride,count=struct.unpack_from('<HH',data,54)
    if stride<56 or phoff+stride*count>len(data): raise ValueError('Bad ELF header: '+name)
    loads=[];relro=[]
    for i in range(count):
        kind,flags,off,va,_,fs,ms,align=struct.unpack_from('<II6Q',data,phoff+stride*i)
        if kind==1:
            loads.append(dict(offset=off,vaddr=va,align=align,
                ok=align>=16384 and align&(align-1)==0 and (va-off)%16384==0 and fs<=ms and off+fs<=len(data)))
        elif kind==0x6474e552:
            relro.append(dict(vaddr=va,end=va+ms,end_aligned_16k=(va+ms)%16384==0))
    return dict(name=name,sha256=hashlib.sha256(data).hexdigest(),bytes=len(data),
                load_ok=bool(loads) and all(l['ok'] for l in loads),loads=loads,relro=relro)

def scan(z, prefix=''):
    result=[]
    for entry in z.infolist():
        n=entry.filename
        if n.endswith('.so') and '/arm64-v8a/' in '/'+n:
            result.append(inspect_elf(z.read(entry),prefix+n))
        elif not prefix and ((n.startswith('libs/release/') and n.endswith('.aar')) or n.endswith('.apk')):
            with zipfile.ZipFile(io.BytesIO(z.read(entry))) as inner:
                result.extend(scan(inner,n+'!'))
    return result

def verify_elf(path, report=None):
    with zipfile.ZipFile(path) as z: items=scan(z)
    missing=sorted({'libc++_shared.so','libgodot_android.so'}-{i['name'].split('/')[-1] for i in items})
    ok=not missing and all(i['load_ok'] for i in items)
    if report:
        with Path(report).open('x',encoding='utf-8') as f:
            json.dump(dict(file=Path(path).name,load_ok=ok,missing=missing,items=items),f,indent=2)
    for i in items:
        print(i['name'],'LOAD', [hex(l['align']) for l in i['loads']], 'PASS' if i['load_ok'] else 'FAIL',
              'RELRO end 16K:', [r['end_aligned_16k'] for r in i['relro']])
    if not ok: raise SystemExit('ELF LOAD failed or missing arm64 libraries: '+str(missing))
    print('PT_LOAD check only. Inspect RELRO, ZIP and device separately.')
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path)
    p.add_argument('--report',type=Path)
    a=p.parse_args()
    verify_elf(a.archive,a.report)
