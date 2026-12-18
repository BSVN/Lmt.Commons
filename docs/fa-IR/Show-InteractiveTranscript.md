---
_lang: fa-IR
---
# Show-InteractiveTranscript

یک ضبطِ رونوشت تعاملی را در کنسول پخش می‌کند.

`Show-InteractiveTranscript` جریان خروجی یک فایل asciicast v2/v3 (`.cast`)
را - که [Start-InteractiveTranscript](Start-InteractiveTranscript.md) ضبط
کرده یا `asciinema rec` ساخته است - با زمان‌بندی اصلی در کنسول جاری
بازپخش می‌کند. این cmdlet معادل بومیِ PowerShell برای `asciinema play` است
و سناریوهای بازبینی را مستقیماً داخل PowerShell پوشش می‌دهد.

## نحو

```powershell
Show-InteractiveTranscript [-Path] <string> [-IdleTimeLimit <double>] [-Speed <double>]
```

## پارامترها

- **Path** - فایل asciicast (`.cast`)ی که باید پخش شود. اجباری، در موقعیت
  0، و ورودی خط لوله را می‌پذیرد (`Get-ChildItem .\audit\*.cast |
  Show-InteractiveTranscript` هر ضبط را یکی پس از دیگری پخش می‌کند).
- **IdleTimeLimit** - وقتی بزرگ‌تر از صفر باشد (بر حسب ثانیه)، مکث‌های
  بلندتر از این حد به آن کوتاه می‌شوند؛ همان رفتاری که گزینهٔ
  `--idle-time-limit` در asciinema دارد. صفر (پیش‌فرض) زمان‌بندی اصلی را
  نگه می‌دارد.
- **Speed** - ضریب سرعت پخش؛ `1` (پیش‌فرض) یعنی سرعت اصلی. مقدارهای `0.1`
  (ده برابر کندتر) تا `100` (صد برابر تندتر) پذیرفته می‌شوند.

## مثال‌ها

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast
```

ضبط را با سرعت اصلی بازپخش می‌کند.

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast -Speed 4 -IdleTimeLimit 2
```

چهار برابر تندتر بازپخش می‌کند و از مکث‌های بلندتر از دو ثانیه می‌گذرد.

```powershell
asciinema play .\audit\session01.cast
```

همین فایل با اکوسیستم باز `asciicast` نیز پخش می‌شود - ضبط‌ها فایل‌های
استاندارد asciicast v2/v3 هستند.

## نکات

- رخدادهای ورودی (`i`) بازپخش نمی‌شوند؛ رخدادهای تغییر اندازه (`r`) نادیده
  گرفته می‌شوند - کنسول جاری اندازهٔ خود را نگه می‌دارد.
- هر دو نسخهٔ asciicast پشتیبانی می‌شوند: v2 (زمان‌های مطلق رخدادها) و v3
  (فاصله‌های زمانی هر رخداد، طبق پیش‌نویس RFC 421)؛ فاصله‌های v3 در طول
  پخش به زمان‌های مطلق نرمال می‌شوند.
- در Windows، رمزگذاری خروجی کنسول برای مدت پخش موقتاً به UTF-8 تغییر
  می‌کند و بعد بازمی‌گردد: میزبان‌های Windows PowerShell 5.1 خروجی
  `[Console]` را از صفحهٔ کد خروجی کنسول می‌نویسند، و بدون این کار
  نویسه‌های خارج از CP437 (مثلاً خطوط ضخیم جدول‌کشی) به‌صورت `?` نمایش
  داده می‌شدند. خودِ فایل cast در هر صورت UTF-8 و بدون افت داده است.

## همچنین ببینید

- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
- [Stop-InteractiveTranscript](Stop-InteractiveTranscript.md)
- [about_Bsn.Host](about_Bsn.Host.md)
