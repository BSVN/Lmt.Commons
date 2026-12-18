---
_lang: fa-IR
---
# Stop-InteractiveTranscript

رونوشت تعاملیِ در حال اجرا در نشست جاری را متوقف می‌کند.

`Stop-InteractiveTranscript` نیمهٔ `Stop-Transcript` از گردش کاریِ شبیه
`Start-Transcript` است که ماژول `Bsn.Host` ارائه می‌دهد: فایل castی را که
[Start-InteractiveTranscript](Start-InteractiveTranscript.md) آغاز کرده
نهایی می‌کند و کنترل را به شل بیرونی برمی‌گرداند.

## نحو

```powershell
Stop-InteractiveTranscript [-WhatIf] [-Confirm]
```

## نحوهٔ کار

این cmdlet باید **داخل** نشست ضبط‌شده اجرا شود - یعنی در شل تودرتویی که
[Start-InteractiveTranscript](Start-InteractiveTranscript.md) باز کرده است،
یا در هر فرزندِ آن. این cmdlet یک درخواست توقف در فایلی می‌نویسد که
متغیر محیطی `BsnHostRecordingStopFile` نامش را تعیین می‌کند؛ موتور ضبط و
همهٔ فرزندان ضبط‌شده این متغیر را به ارث می‌برند. موتور این فایل را تحت
نظر دارد و cast را به‌سرعت نهایی می‌کند.

- در Windows، شل ضبط‌شدهٔ پیش‌فرض (`pwsh`) ماژول `Bsn.Host` را به‌طور خودکار
  وارد می‌کند، پس این cmdlet بدون هیچ کاری داخل ضبط در دسترس است.
- تایپ `exit` در شل ضبط‌شده هم ضبط را نهایی می‌کند.
- با `-Command`، ضبط با پایان یافتن دستور تمام می‌شود؛ این cmdlet فقط
  برای ضبطِ شل تعاملی لازم است.

## مثال‌ها

```powershell
Start-InteractiveTranscript
PS> ...
PS> Stop-InteractiveTranscript
```

از ورود به نشست ضبط‌شده تا زمانی که `Stop-InteractiveTranscript` فایل cast
را نهایی کند و به نشست PowerShell بیرونی برگردد، همه چیز ضبط می‌شود - از
جمله کارهایی که در این فاصله انجام می‌دهید، مثل اجرای برنامه‌های TUI.

```powershell
Stop-InteractiveTranscript -WhatIf
```

نشان می‌دهد بدون نوشتن هیچ درخواست توقفی چه اتفاقی می‌افتد.

## پارامترها

- **WhatIf** - نشان می‌دهد بدون دست زدن به هیچ چیزی چه اتفاقی می‌افتد.
- **Confirm** - پیش از نوشتن درخواست توقف، تأیید می‌خواهد.

## نکات

- وقتی هیچ ضبطی در نشست فعال نیست، این cmdlet به‌جای دست زدن به هر چیزی،
  یک خطای خاتمه‌دهندهٔ توضیح‌دار پرتاب می‌کند.
- اگر از قبل یک درخواست توقف در انتظار باشد، این cmdlet کاری نمی‌کند؛ پس
  فراخوانیِ دوبارهٔ آن بی‌خطر است.

## همچنین ببینید

- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
- [Show-InteractiveTranscript](Show-InteractiveTranscript.md)
- [about_Bsn.Host](about_Bsn.Host.md)
- `Start-Transcript`، `Stop-Transcript`
