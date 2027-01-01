import struct as s, subprocess, re
from pathlib import Path
from PIL import Image
B=0x400000
align=lambda n,a:(n+a-1)//a*a
symbols={k:int(v,16) for v,k in re.findall(r'^([0-9a-f]+) \w (\w+)$',subprocess.check_output(['nm','-n','launcher.elf'],text=True),re.M)}
sections={}
for line in subprocess.check_output(['objdump','-h','launcher.elf'],text=True).splitlines():
 m=re.match(r'\s*\d+\s+(\.\w+)\s+([0-9a-f]+)\s+([0-9a-f]+)',line)
 if m: sections[m[1]]=(int(m[2],16),int(m[3],16)-B)
ID=symbols['idata_base']-B
dlls={
 'KERNEL32.dll':['GetModuleFileNameW','GetEnvironmentVariableW','CreateDirectoryW','CopyFileW','CreateFileW','WriteFile','CloseHandle','MoveFileExW','GetFileAttributesW','ExitProcess','GetLastError','DeleteFileW'],
 'SHELL32.dll':['ShellExecuteW','SHGetFolderPathW'],
 'OLE32.dll':['CoInitializeEx','CoCreateInstance','CoUninitialize'],
 'USER32.dll':['MessageBoxW']}
buf=bytearray(176)
descriptor_offset=len(buf);buf.extend(b'\0'*100)
def add(data,alignment=1):
 off=align(len(buf),alignment);buf.extend(b'\0'*(off-len(buf)));buf.extend(data);return ID+off
iat=0
for di,(dll,names) in enumerate(dlls.items()):
 dllrva=add(dll.encode()+b'\0')
 pointers=[add(b'\0\0'+x.encode()+b'\0',2) for x in names]
 table=b''.join(s.pack('<Q',p) for p in pointers+[0])
 ilt=add(table,8);buf[iat:iat+len(table)]=table
 s.pack_into('<IIIII',buf,descriptor_offset+20*di,ilt,0,0,dllrva,ID+iat)
 iat+=len(table)
assert iat==176
# Minimal resource tree: RT_ICON and RT_GROUP_ICON, UTF-neutral language.
import base64,io
icon=re.search(r'data:image/png;base64,([A-Za-z0-9+/=]+)',Path('index.html').read_text()).group(1)
img=Image.open(io.BytesIO(base64.b64decode(icon))).resize((256,256))
bio=io.BytesIO();img.save(bio,format='PNG');png=bio.getvalue()
rsrc_rva=align(ID+len(buf),4096)
rsrc=bytearray(144)
def directory(off,entries):
 s.pack_into('<IIHHHH',rsrc,off,0,0,0,0,0,len(entries))
 for i,(k,v) in enumerate(entries):s.pack_into('<II',rsrc,off+16+8*i,k,v)
# Root size 32, each child directory 24; leaves and data entries.
directory(0,[(3,0x80000000|32),(14,0x80000000|56)])
directory(32,[(1,0x80000000|80)]);directory(56,[(1,0x80000000|104)])
# extend to cover language dirs and two data records
rsrc.extend(b'\0'*(160-len(rsrc)))
directory(80,[(1033,128)]);directory(104,[(1033,144)])
group=s.pack('<HHHBBBBHHIH',0,1,1,0,0,0,0,1,32,len(png),1)
png_off=len(rsrc);rsrc.extend(png);grp_off=align(len(rsrc),4);rsrc.extend(b'\0'*(grp_off-len(rsrc)));rsrc.extend(group)
s.pack_into('<IIII',rsrc,128,rsrc_rva+png_off,len(png),0,0)
s.pack_into('<IIII',rsrc,144,rsrc_rva+grp_off,len(group),0,0)
# Windows PE32+ headers, fixed image base matching link layout.
parts=[('.text',sections['.text'][1],Path('text.bin').read_bytes(),sections['.text'][0],0x60000020),
 ('.rdata',sections['.rdata'][1],Path('rdata.bin').read_bytes(),sections['.rdata'][0],0x40000040)]
if '.bss' in sections:
 size,va=sections['.bss'];parts.append(('.data',va,b'',size,0xc0000080))
parts.extend([('.idata',ID,bytes(buf),len(buf),0xc0000040),('.rsrc',rsrc_rva,bytes(rsrc),len(rsrc),0x40000040)])
headers_size=align(0x80+4+20+240+40*len(parts),512)
dos=bytearray(0x80);dos[:2]=b'MZ';s.pack_into('<I',dos,0x3c,0x80)
coff=s.pack('<HHIIIHH',0x8664,len(parts),0,0,0,240,0x0023)
opt=bytearray(240)
s.pack_into('<HBBIIIII',opt,0,0x20b,1,0,align(len(parts[0][2]),512),sum(align(len(p[2]),512) for p in parts[1:]),sections.get('.bss',(0,0))[0],symbols['entry']-B,parts[0][1])
s.pack_into('<QII',opt,24,B,4096,512)
s.pack_into('<HHHHHH',opt,40,6,0,1,1,6,0)
s.pack_into('<IIIIHH',opt,52,0,align(max(va+vs for _,va,_,vs,_ in parts),4096),headers_size,0,2,0x0100)
s.pack_into('<QQQQII',opt,72,1048576,4096,1048576,4096,0,16)
s.pack_into('<II',opt,112+8,ID+descriptor_offset,100)
s.pack_into('<II',opt,112+16,rsrc_rva,len(rsrc))
s.pack_into('<II',opt,112+12*8,ID,176)
rawpos=headers_size;st=bytearray();body=bytearray()
for name,va,data,vs,flags in parts:
 rawsize=align(len(data),512)
 st.extend(s.pack('<8sIIIIIIHHI',name.encode(),vs,va,rawsize,rawpos if rawsize else 0,0,0,0,0,flags))
 body.extend(data);body.extend(b'\0'*(rawsize-len(data)));rawpos+=rawsize
header=bytes(dos)+b'PE\0\0'+coff+opt+st
assert len(header)<=headers_size
out=Path('../Testbek_Setup.exe');out.write_bytes(header+b'\0'*(headers_size-len(header))+body)
print(out,out.stat().st_size,'entry',hex(symbols['entry']-B))
