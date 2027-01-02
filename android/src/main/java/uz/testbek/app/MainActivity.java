package uz.testbek.app;
import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.webkit.*;
import android.widget.Toast;
import android.view.ViewGroup;
import android.graphics.Color;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import org.json.JSONObject;

public final class MainActivity extends Activity {
 static final String ORIGIN="https://appassets.androidplatform.net", PAGE=ORIGIN+"/index.html";
 static final String MANIFEST="https://raw.githubusercontent.com/Sanjarbek7364/testbek-minus/main/android/update.json";
 static final String SUPABASE="eoqbmpskdyybohitsyfr.supabase.co";
 static final int PICK=11,SAVE=12,INSTALL_PERMISSION=13;
 WebView web; ValueCallback<Uri[]> picker; byte[] pendingSave; boolean checking=false, pendingInstall=false; long lastCheck=0;
 @Override public void onCreate(Bundle b){
  super.onCreate(b);
  web=new WebView(this);web.setBackgroundColor(Color.WHITE);setContentView(web,new ViewGroup.LayoutParams(-1,-1));
  if(Build.VERSION.SDK_INT>=35)web.setOnApplyWindowInsetsListener((v,insets)->{android.graphics.Insets i=insets.getInsets(android.view.WindowInsets.Type.systemBars()|android.view.WindowInsets.Type.displayCutout()|android.view.WindowInsets.Type.ime());v.setPadding(i.left,i.top,i.right,i.bottom);return insets;});
  WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(true);s.setAllowFileAccess(false);s.setAllowContentAccess(true);
  s.setAllowFileAccessFromFileURLs(false);s.setAllowUniversalAccessFromFileURLs(false);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);s.setSupportMultipleWindows(false);s.setJavaScriptCanOpenWindowsAutomatically(false);
  WebView.setWebContentsDebuggingEnabled(false);
  web.addJavascriptInterface(new Bridge(),"TestbekAndroid");
  web.setWebViewClient(new WebViewClient(){
   @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){
    Uri u=r.getUrl();if(PAGE.equals(u.toString()))return false;
    if(r.isForMainFrame()&&r.hasGesture()&&"https".equals(u.getScheme()))external(u);
    return true;
   }
   @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){
    Uri u=r.getUrl();
    if("https".equals(u.getScheme())&&"appassets.androidplatform.net".equals(u.getHost())&&"/index.html".equals(u.getPath())){
     try{Map<String,String> h=new HashMap<>();h.put("Cache-Control","no-store");h.put("X-Content-Type-Options","nosniff");
      h.put("Content-Security-Policy","default-src 'none'; script-src 'unsafe-inline' 'wasm-unsafe-eval' blob:; style-src 'unsafe-inline'; img-src data: blob:; font-src data: blob:; worker-src blob:; connect-src https://"+SUPABASE+"; object-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'");
      return new WebResourceResponse("text/html","UTF-8",200,"OK",h,getAssets().open("index.html"));
     }catch(IOException e){return blocked();}
    }
    if("https".equals(u.getScheme())&&SUPABASE.equals(u.getHost()))return null;
    if("blob".equals(u.getScheme())||"data".equals(u.getScheme())||"content".equals(u.getScheme()))return null;
    return blocked();
   }
  });
  web.setWebChromeClient(new WebChromeClient(){
   @Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> callback,FileChooserParams p){
    if(picker!=null)picker.onReceiveValue(null);picker=callback;
    Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT);i.addCategory(Intent.CATEGORY_OPENABLE);i.setType("*/*");
    i.putExtra(Intent.EXTRA_MIME_TYPES,new String[]{"application/pdf","application/vnd.openxmlformats-officedocument.wordprocessingml.document","application/vnd.openxmlformats-officedocument.spreadsheetml.sheet","application/vnd.ms-excel","text/plain","application/json"});
    try{startActivityForResult(i,PICK);return true;}catch(Exception e){picker.onReceiveValue(null);picker=null;return false;}
   }
  });
  web.loadUrl(PAGE);
 }
 WebResourceResponse blocked(){return new WebResourceResponse("text/plain","UTF-8",403,"Forbidden",Collections.emptyMap(),new ByteArrayInputStream(new byte[0]));}
 void external(Uri u){try{startActivity(new Intent(Intent.ACTION_VIEW,u));}catch(Exception e){toast("Havola ochilmadi.");}}
 void toast(String s){runOnUiThread(()->Toast.makeText(this,s,Toast.LENGTH_LONG).show());}
 boolean trusted(){String url=web.getUrl();return PAGE.equals(url);}
 class Bridge {
  @JavascriptInterface public void checkUpdate(){runOnUiThread(()->{if(trusted())MainActivity.this.checkUpdate(true);});}
  @JavascriptInterface public boolean autoCheck(){return getPreferences(MODE_PRIVATE).getBoolean("auto",true);}
  @JavascriptInterface public void setAutoCheck(boolean enabled){runOnUiThread(()->{if(trusted()){getPreferences(MODE_PRIVATE).edit().putBoolean("auto",enabled).apply();if(enabled)MainActivity.this.checkUpdate(false);}});}
  @JavascriptInterface public void saveFile(String filename,String encoded){runOnUiThread(()->{
   if(!trusted()||encoded==null||encoded.length()>24*1024*1024||pendingSave!=null)return;
   try{pendingSave=android.util.Base64.decode(encoded,android.util.Base64.NO_WRAP);
    Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT);i.addCategory(Intent.CATEGORY_OPENABLE);i.setType(filename.endsWith(".csv")?"text/csv":"application/json");
    i.putExtra(Intent.EXTRA_TITLE,filename.replaceAll("[^a-zA-Z0-9._-]","_"));startActivityForResult(i,SAVE);
   }catch(Exception e){pendingSave=null;toast("Fayl saqlanmadi.");}
  });}
 }
 @Override protected void onActivityResult(int req,int result,Intent data){super.onActivityResult(req,result,data);
  if(req==PICK&&picker!=null){Uri uri=result==RESULT_OK&&data!=null?data.getData():null;picker.onReceiveValue(uri!=null&&"content".equals(uri.getScheme())?new Uri[]{uri}:null);picker=null;}
  if(req==SAVE){byte[] bytes=pendingSave;pendingSave=null;if(result==RESULT_OK&&data!=null&&bytes!=null){try(OutputStream out=getContentResolver().openOutputStream(data.getData())){if(out==null)throw new IOException();out.write(bytes);toast("Fayl saqlandi.");}catch(Exception e){toast("Saqlashda xato.");}}}
  if(req==INSTALL_PERMISSION&&pendingInstall){pendingInstall=false;if(Build.VERSION.SDK_INT<26||getPackageManager().canRequestPackageInstalls())installVerified();}
 }
 @Override protected void onResume(){super.onResume();if(getPreferences(MODE_PRIVATE).getBoolean("auto",true)&&System.currentTimeMillis()-lastCheck>6*60*60*1000L)checkUpdate(false);}
 @Override public void onBackPressed(){if(web!=null&&web.canGoBack())web.goBack();else super.onBackPressed();}
 long version(){try{PackageInfo p=getPackageManager().getPackageInfo(getPackageName(),0);return Build.VERSION.SDK_INT>=28?p.getLongVersionCode():p.versionCode;}catch(Exception e){return 120;}}
 void checkUpdate(boolean manual){
  if(checking)return;checking=true;lastCheck=System.currentTimeMillis();
  new Thread(()->{try{byte[] bytes=readUrl(MANIFEST,65536);JSONObject j=new JSONObject(new String(bytes,StandardCharsets.UTF_8));long v=j.getLong("versionCode");String name=j.getString("versionName"),url=j.getString("downloadUrl"),sha=j.getString("sha256").toLowerCase(Locale.ROOT);
   if(v<=version()){if(manual)toast("Sizda eng yangi Android versiyasi mavjud.");return;}
   if(!j.optString("packageName").equals(getPackageName())||!sha.matches("[a-f0-9]{64}")||!allowedDownload(url))throw new IOException("Manifest yaroqsiz.");
   runOnUiThread(()->{if(!isFinishing())new AlertDialog.Builder(this).setTitle("Testbek "+name).setMessage("Yangi versiya mavjud. APK yuklab olinsinmi? O‘rnatishda Android tasdig‘i kerak bo‘ladi.").setNegativeButton("Keyin",null).setPositiveButton("Yuklab olish",(d,w)->downloadUpdate(url,sha,v)).show();});
  }catch(Exception e){if(manual)toast("Yangilanish tekshirilmadi. Internetni tekshiring.");}finally{runOnUiThread(()->checking=false);}}).start();
 }
 boolean allowedDownload(String s){try{URI u=new URI(s);return "https".equals(u.getScheme())&&"github.com".equalsIgnoreCase(u.getHost())&&u.getUserInfo()==null&&u.getPath().startsWith("/Sanjarbek7364/testbek-minus/releases/download/android-v")&&u.getPath().endsWith("/Testbek.apk");}catch(Exception e){return false;}}
 HttpURLConnection connect(String str)throws Exception{URL u=new URL(str);if(!"https".equals(u.getProtocol()))throw new IOException("HTTPS required");HttpURLConnection c=(HttpURLConnection)u.openConnection();c.setConnectTimeout(20000);c.setReadTimeout(30000);c.setInstanceFollowRedirects(true);c.setRequestProperty("Cache-Control","no-cache");if(c.getResponseCode()!=200){c.disconnect();throw new IOException("HTTP");}if(!"https".equals(c.getURL().getProtocol())){c.disconnect();throw new IOException("Redirect");}return c;}
 byte[] readUrl(String url,int limit)throws Exception{HttpURLConnection c=connect(url);try(InputStream in=c.getInputStream();ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] buf=new byte[8192];int n,total=0;while((n=in.read(buf))!=-1){total+=n;if(total>limit)throw new IOException("Size limit");out.write(buf,0,n);}return out.toByteArray();}finally{c.disconnect();}}
 String hex(byte[] b){StringBuilder s=new StringBuilder();for(byte x:b)s.append(String.format(Locale.ROOT,"%02x",x&255));return s.toString();}
 File updateFile(){return new File(getCacheDir(),"testbek-update.apk");}
 void downloadUpdate(String url,String sha,long requestedVersion){
  if(checking)return;checking=true;toast("Yangilanish yuklanmoqda…");
  new Thread(()->{File tmp=new File(getCacheDir(),"testbek-update.tmp");try{MessageDigest md=MessageDigest.getInstance("SHA-256");HttpURLConnection c=connect(url);try(InputStream in=c.getInputStream();OutputStream out=new FileOutputStream(tmp)){byte[] b=new byte[16384];int n;long total=0;while((n=in.read(b))!=-1){total+=n;if(total>100*1024*1024L)throw new IOException("Size");out.write(b,0,n);md.update(b,0,n);}}finally{c.disconnect();}
    if(!sha.equals(hex(md.digest()))||!verifyApk(tmp,requestedVersion))throw new SecurityException("APK tekshiruvi muvaffaqiyatsiz");
    if(updateFile().exists()&&!updateFile().delete())throw new IOException("Old file");if(!tmp.renameTo(updateFile()))throw new IOException("Rename");
    runOnUiThread(()->installVerified());
   }catch(Exception e){tmp.delete();toast("Yangilanishni yuklab yoki tekshirib bo‘lmadi.");}finally{runOnUiThread(()->checking=false);}}).start();
 }
 boolean verifyApk(File f,long target)throws Exception{
  PackageManager pm=getPackageManager();int flags=Build.VERSION.SDK_INT>=28?PackageManager.GET_SIGNING_CERTIFICATES:PackageManager.GET_SIGNATURES;
  PackageInfo installed=pm.getPackageInfo(getPackageName(),flags),incoming=pm.getPackageArchiveInfo(f.getAbsolutePath(),flags);
  if(incoming==null||!getPackageName().equals(incoming.packageName))return false;
  long incomingVersion=Build.VERSION.SDK_INT>=28?incoming.getLongVersionCode():incoming.versionCode;
  if(incomingVersion!=target||incomingVersion<=version())return false;
  Signature[] a=Build.VERSION.SDK_INT>=28?installed.signingInfo.getApkContentsSigners():installed.signatures,b=Build.VERSION.SDK_INT>=28?incoming.signingInfo.getApkContentsSigners():incoming.signatures;
  return a!=null&&b!=null&&a.length==1&&b.length==1&&Arrays.equals(a[0].toByteArray(),b[0].toByteArray());
 }
 void installVerified(){
  if(!updateFile().isFile())return;
  if(Build.VERSION.SDK_INT>=26&&!getPackageManager().canRequestPackageInstalls()){pendingInstall=true;try{startActivityForResult(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+getPackageName())),INSTALL_PERMISSION);}catch(Exception e){pendingInstall=false;toast("Android o‘rnatish ruxsatini bermadi.");}return;}
  try{Uri uri=Uri.parse("content://uz.testbek.app.updates/verified.apk");Intent i=new Intent(Intent.ACTION_VIEW);i.setDataAndType(uri,"application/vnd.android.package-archive");i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);i.setClipData(ClipData.newRawUri("APK",uri));startActivity(i);}catch(Exception e){toast("Android o‘rnatuvchisi topilmadi.");}
 }
}
