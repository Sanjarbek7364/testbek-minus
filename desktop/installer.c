// Native Windows x64 per-user installer and launcher, no CRT.
typedef unsigned long long U64;
typedef unsigned int U32;
typedef unsigned short U16;
typedef unsigned short WCHAR;
typedef void* HANDLE;
typedef int BOOL;
typedef struct { U32 a; U16 b,c; unsigned char d[8]; } GUID;
extern void *kernel_iat[], *shell_iat[], *ole_iat[], *user_iat[];
extern const unsigned char payload_start[], payload_end[];
#define FN(arr,idx,ret,...) ((ret (__attribute__((ms_abi)) *)(__VA_ARGS__))arr[idx])
#define GetModuleFileNameW FN(kernel_iat,0,U32,HANDLE,WCHAR*,U32)
#define GetEnvironmentVariableW FN(kernel_iat,1,U32,const WCHAR*,WCHAR*,U32)
#define CreateDirectoryW FN(kernel_iat,2,BOOL,const WCHAR*,void*)
#define CopyFileW FN(kernel_iat,3,BOOL,const WCHAR*,const WCHAR*,BOOL)
#define CreateFileW FN(kernel_iat,4,HANDLE,const WCHAR*,U32,U32,void*,U32,U32,HANDLE)
#define WriteFile FN(kernel_iat,5,BOOL,HANDLE,const void*,U32,U32*,void*)
#define CloseHandle FN(kernel_iat,6,BOOL,HANDLE)
#define MoveFileExW FN(kernel_iat,7,BOOL,const WCHAR*,const WCHAR*,U32)
#define GetFileAttributesW FN(kernel_iat,8,U32,const WCHAR*)
#define ExitProcess FN(kernel_iat,9,void,U32)
#define GetLastError FN(kernel_iat,10,U32,void)
#define DeleteFileW FN(kernel_iat,11,BOOL,const WCHAR*)
#define ShellExecuteW FN(shell_iat,0,HANDLE,HANDLE,const WCHAR*,const WCHAR*,const WCHAR*,const WCHAR*,int)
#define SHGetFolderPathW FN(shell_iat,1,int,HANDLE,int,HANDLE,U32,WCHAR*)
#define CoInitializeEx FN(ole_iat,0,int,void*,U32)
#define CoCreateInstance FN(ole_iat,1,int,const GUID*,void*,U32,const GUID*,void**)
#define CoUninitialize FN(ole_iat,2,void,void)
#define MessageBoxW FN(user_iat,0,int,HANDLE,const WCHAR*,const WCHAR*,U32)
static WCHAR current[1024], directory[1024], exe[1024], html[1024], temp[1024], linkpath[1024], param[4096];
static const GUID clsid={0x00021401,0,0,{0xc0,0,0,0,0,0,0,0x46}};
static const GUID shelllink={0x000214f9,0,0,{0xc0,0,0,0,0,0,0,0x46}};
static const GUID persist={0x0000010b,0,0,{0xc0,0,0,0,0,0,0,0x46}};
static U32 len(const WCHAR*s){U32 n=0;while(s[n])n++;return n;}
static int copy(WCHAR*d,const WCHAR*s,U32 cap){U32 n=len(s);if(n>=cap)return 0;for(U32 i=0;i<=n;i++)d[i]=s[i];return 1;}
static int cat(WCHAR*d,const WCHAR*s,U32 cap){U32 n=len(d);if(n>=cap)return 0;return copy(d+n,s,cap-n);}
static int equal(const WCHAR*a,const WCHAR*b){while(*a&&*b){WCHAR x=*a++,y=*b++;if(x>='A'&&x<='Z')x+=32;if(y>='A'&&y<='Z')y+=32;if(x!=y)return 0;}return *a==*b;}
static void fail(const WCHAR*text){MessageBoxW(0,text,L"Testbek - Setup",0x10);ExitProcess(1);}
static int fileexists(const WCHAR*p){return GetFileAttributesW(p)!=0xffffffffU;}
static int write_html(){HANDLE h=CreateFileW(temp,0x40000000,0,0,2,0x80,0);if(h==(HANDLE)(U64)-1)return 0;U32 n=(U32)(payload_end-payload_start),done=0;BOOL ok=WriteFile(h,payload_start,n,&done,0);CloseHandle(h);if(!ok||done!=n){DeleteFileW(temp);return 0;}if(!MoveFileExW(temp,html,1|8)){DeleteFileW(temp);return 0;}return 1;}
static int shortcut(int folder){
 if(SHGetFolderPathW(0,folder,0,0,linkpath)<0||!cat(linkpath,L"\\Testbek.lnk",1024))return 0;
 void *lnk=0,*pf=0;
 if(CoCreateInstance(&clsid,0,1,&shelllink,&lnk)<0||!lnk)return 0;
 void **vt=*(void***)lnk;
 int ok=0;
 if(FN(vt,20,int,void*,const WCHAR*)(lnk,exe)>=0){
  FN(vt,9,int,void*,const WCHAR*)(lnk,directory);
  FN(vt,7,int,void*,const WCHAR*)(lnk,L"Testbek - PDF/DOCX test platformasi");
  if(FN(vt,0,int,void*,const GUID*,void**)(lnk,&persist,&pf)>=0&&pf){
   void **pvt=*(void***)pf;ok=FN(pvt,6,int,void*,const WCHAR*,BOOL)(pf,linkpath,1)>=0;
   FN(pvt,2,U32,void*)(pf);
  }
 }
 FN(vt,2,U32,void*)(lnk);return ok;
}
static void open_app(){
 // Use the installed browser's dedicated app-style window if Edge is present.
 copy(param,L"--app=\"file:///",4096);U32 n=len(param);
 const WCHAR*hex=L"0123456789ABCDEF";
 for(U32 i=0;html[i]&&n<4080;i++){WCHAR c=html[i];if(c=='\\')c='/';if(c==' '||c=='%'||c=='#'||c=='?'||c=='"'){param[n++]='%';param[n++]=hex[(c>>4)&15];param[n++]=hex[c&15];}else param[n++]=c;}
 param[n++]='"';param[n]=0;
 if((U64)ShellExecuteW(0,L"open",L"msedge.exe",param,directory,1)<=32){
  if((U64)ShellExecuteW(0,L"open",html,0,directory,1)<=32)fail(L"Testbekni ochib bo'lmadi. Chrome yoki Microsoft Edge brauzerini o'rnating.");
 }
}
void entry(void){
 U32 n=GetModuleFileNameW(0,current,1024);if(!n||n>=1024)fail(L"Dastur manzili topilmadi.");
 n=GetEnvironmentVariableW(L"LOCALAPPDATA",directory,1024);if(!n||n>=1000||!cat(directory,L"\\Testbek",1024))fail(L"Mahalliy ilovalar papkasi topilmadi.");
 if(!CreateDirectoryW(directory,0)&&GetLastError()!=183)fail(L"Testbek papkasini yaratib bo'lmadi.");
 copy(exe,directory,1024);cat(exe,L"\\Testbek.exe",1024);copy(html,directory,1024);cat(html,L"\\index.html",1024);copy(temp,directory,1024);cat(temp,L"\\index.tmp",1024);
 int installing=!equal(current,exe);
 if(installing){
  if(!CopyFileW(current,exe,0))fail(L"Testbek.exe faylini joylab bo'lmadi.");
  if(!write_html())fail(L"Testbek ma'lumotlarini yozib bo'lmadi.");
  int res=CoInitializeEx(0,2);int shortcuts=0;
  if(res>=0){shortcuts=shortcut(0x10)+shortcut(0x02);CoUninitialize();}
  MessageBoxW(0,shortcuts?L"Testbek 1.2 muvaffaqiyatli o'rnatildi. Testbek yorlig'i orqali qayta ochishingiz mumkin.":L"Testbek 1.2 o'rnatildi. Yorliq yaratilmadi; Testbek.exe fayli LocalAppData\\Testbek papkasida.",L"Testbek - Setup",0x40);
 }else if(!fileexists(html)&&!write_html())fail(L"Testbek HTML faylini tiklab bo'lmadi.");
 open_app();ExitProcess(0);
}
