# Testbek — 1.2.0
PDF va DOCX hujjatlaridan interaktiv test yaratish dasturi.

## Windows uchun yuklab olish
**[Testbek_Setup.exe](https://github.com/Sanjarbek7364/testbek-minus/raw/refs/heads/main/Testbek_Setup.exe)** (x64, 5.9 MiB).

O‘rnatuvchi Testbekni joriy foydalanuvchi uchun LocalAppData\Testbek papkasiga o‘rnatadi va Microsoft Edge orqali alohida oynada ochadi. Edge mavjud bo‘lmasa, standart brauzer ishlatiladi. EXE raqamli imzolanmagan. Haqiqiy Windows kompyuterida amaliy sinov hali o‘tkazilmagan.

## Funksiyalar
- Matnli PDF, DOCX va TXT importi
- Test savollari va javoblar kalitini aniqlash, tahrirlash
- Javoblarni aralashtirish, taymer, ball, xatolar tahlili
- Mahalliy admin panel, CSV eksporti va JSON zaxira
- Yangilanish bo‘limi

## Yangilanishlar
Ilovadagi **Yangilanish** menyusida quyidagi HTTPS manifestini kiriting:
```
https://raw.githubusercontent.com/Sanjarbek7364/testbek-minus/main/update.json
```
1.2.0 versiyasidan boshlab ushbu manzil avtomatik kiritilgan. Yangilanishni tekshiring. Yangi versiya uchun avval JSON zaxirani saqlang, so‘ng yangi EXE faylini ishga tushiring. Yangi binary va manifestdagi versiya hamda SHA-256 birga yangilanishi kerak. O‘rnatuvchi ma'lumotlar saqlanadigan brauzer profilini o‘chirmaydi. Avtomatik EXE o‘rnatish yo‘q.

## Manba kodi
- `index.html` — mustaqil HTML, CSS, JavaScript, PDF.js va uning resurslari.
- `desktop/` — Windows x64 o‘rnatuvchi manba kodi va yig‘ish vositalari.
- `supabase/` — shaxsiy ma’lumotlar uchun RLS migratsiyasi va REST adapteri. Testbek alohida Supabase loyihasiga ulangan. 002 migratsiya jonli bazada qo‘llangan.
- `update.json` — yangilanish manifesti.

## Cheklovlar
Matnli PDF qo‘llanadi; skanerlangan hujjat OCR talab qiladi. Mehmon testlari faqat qurilmada saqlanadi; kirgan akkauntning shaxsiy testlari va natijalari Supabase bilan sinxronlanadi. Rasmiy imtihonlar uchun serverda ball hisoblash va autentifikatsiya kerak. PDF.js litsenziyasi HTML ichida berilgan.

### O‘rnatuvchi yig‘ish (Linux x64)
GNU GCC, binutils, Python 3 va Pillow talab qilinadi:
```sh
cd desktop
cp ../index.html .
gcc -c installer.c -o installer.o -O2 -mabi=ms -fshort-wchar -fno-stack-protector -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-builtin -fno-pie -fno-pic -ffreestanding -mno-red-zone
as --64 -o payload.o payload.S
ld -m elf_x86_64 -T layout.ld -o launcher.elf installer.o payload.o
objcopy --dump-section .text=text.bin --dump-section .rdata=rdata.bin launcher.elf
python build_pe.py
```

## 1.2.0 — Supabase Auth
- Email va parol bilan ro‘yxatdan o‘tish/kirish, sessiyani eslab qolish, chiqish.
- Email tasdiqlash uchun Supabase xatidagi havola ishlatiladi; tasdiqlagandan keyin EXEga qaytib kiring.
- Parol tiklash oynasi: Testbek Supabase xatidagi ochilmagan tiklash havolasini faqat Testbek tiklash oynasiga joylang (boshqalar bilan bo‘lishmang). Yangi parolni kiriting.
- Profil va shaxsiy workspace; foydalanuvchi o‘z rolini o‘zgartira olmaydi. O‘qituvchi yoki admin rolini loyiha egasi server tomonidan belgilaydi. Hozircha global admin, guruhlar va boshqa o‘quvchilar testlari boshqaruvi yo‘q.
- Mehmon rejimi va eski ma’lumotlarni akkauntga nusxalash: Profil → Mehmon testlarini import qilish.
- Bulut sync revision orqali boshqa qurilmadagi o‘zgarishlarni aniqlaydi. To‘qnashuv bo‘lsa, zaxira saqlab mahalliy/bulut nusxasini tanlang.
- Email yetkazilishi (SMTP) va Windows'dagi jonli kirish/qayta tiklash hali amaliy hisob bilan sinovdan o'tkazilmagan. Alohida Supabase login hisoblari boshqa Bek ilovalari bilan avtomatik umumiy emas.
- 1.1.0 ma'lumotlar bazasi migratsiyasi tarixiy; 002 migratsiyasi auth va haqiqiy shaxsiy workspace uchun ishlatiladi. Frontendga faqat publishable key joylangan; service-role key ishlatilmaydi.

Sinovlar: JavaScript sintaksisi, mock akkaunt/bulut sync va konflikt, PE format, Supabase RLS va role grant, Supabase advisors tekshirildi. Windows ishga tushirish va real SMTP alohida sinov talab qiladi.
