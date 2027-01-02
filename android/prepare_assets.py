from pathlib import Path
import re, base64, xml.etree.ElementTree as ET
root=Path(__file__).resolve().parent.parent
html=(root/'index.html').read_text()
version=ET.parse(root/'android'/'src'/'main'/'AndroidManifest.xml').getroot().attrib['{http://schemas.android.com/apk/res/android}versionName']
icon=base64.b64encode((root/'android'/'src'/'main'/'res'/'drawable'/'ic_launcher.png').read_bytes()).decode()
html=re.sub(r'(<link rel="icon" href="data:image/png;base64,)[^"]+',lambda m:m.group(1)+icon,html,count=1)
html=re.sub(r'Testbek [0-9]+\.[0-9]+\.[0-9]+','Testbek '+version,html)
# The Android update path must not offer the Windows installer.
start=html.index('function updates(){')
end=html.index('async function updateSave(',start)
html=html[:start]+'''function updates(){return head('Yangilanish','Android versiyasi va yangilanish sozlamalari.')+'<section class="card"><h2>Testbek Android</h2><p>Yangi APK mavjud bo‘lsa, Android orqali o‘rnatishingiz mumkin.</p><label class="checkbox"><input type="checkbox" id="android-auto-check" '+(TestbekAndroid.autoCheck()?'checked':'')+'> Yangilanishni avtomatik tekshirish</label><div class="controls">'+button('Yangilanishni tekshirish','androidUpdate')+button('Zaxira olish','backup','secondary')+'</div></section>'}'''+html[end:]
html=html.replace("case'updateSave':updateSave(false);break;","case'androidUpdate':TestbekAndroid.checkUpdate();break;case'updateSave':updateSave(false);break;")
html=html.replace("document.addEventListener('input',e=>{if(view!=='edit')return;","document.addEventListener('input',e=>{if(e.target.id==='android-auto-check'){TestbekAndroid.setAutoCheck(e.target.checked);return}if(view!=='edit')return;")
m=re.search(r'function download\(name,content,type\)\{[^\n]+\}',html)
assert m, 'Download function not found'
html=html[:m.start()]+'''function download(name,content,type){try{let bytes=new TextEncoder().encode(content),s='';for(let i=0;i<bytes.length;i+=16384)s+=String.fromCharCode(...bytes.subarray(i,i+16384));TestbekAndroid.saveFile(name,btoa(s))}catch(e){toast('Faylni saqlashda xato.')}}'''+html[m.end():]
html=html.replace('Versiya 1.2 · Windows','Versiya '+version+' · Android').replace('Windows uchun mustaqil nashr','Android uchun mustaqil nashr')
assets=root/'android'/'src'/'main'/'assets';assets.mkdir(parents=True,exist_ok=True)
(assets/'index.html').write_text(html)
script=re.search(r'<script type="module">(.*?)</script>',html,re.S).group(1)
(root/'android'/'generated-check.mjs').write_text(script)
