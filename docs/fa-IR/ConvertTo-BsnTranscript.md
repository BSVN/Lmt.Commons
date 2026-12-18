---
_lang: fa-IR
---
# ConvertTo-BsnTranscript

یک ضبط asciicast (`.cast`) را به یک رونوشت متنی به سبک Start-Transcript
تبدیل می‌کند: رندرِ قابل‌خواندنِ مدرکِ ضبط‌شده برای حسابرسان (issue
[#22](https://github.com/BSVN/Lmt.Commons/issues/22)).

یک ضبط، چند مصرف‌کننده - لایه‌بندیِ عمدی، بدون تجزیه‌گرهای موازی:

| خروجی | مصرف‌کننده |
|---|---|
| فایل `.cast` | مدرک بی‌نقص تا سطح بیت، قابل‌پخش |
| پخش‌کنندهٔ `Show-InteractiveTranscript` | انسان‌ها، پخش تعاملی |
| `.txt` به سبک `Start-Transcript` (**این cmdlet**) | انسان‌ها / حسابرسان - رندر قابل‌خواندن مدرک |

## نحوهٔ استفاده

```powershell
ConvertTo-BsnTranscript session01.cast -OutPath session01.txt     # فایل متنی کلاسیک
ConvertTo-BsnTranscript session01.cast | Set-Content audit01.txt  # از طریق خط لوله
Get-ChildItem .\audit -Filter *.cast | ConvertTo-BsnTranscript    # همهٔ ضبط‌ها
```

این تبدیل خالص است: از همان تجزیه‌گر `Get-BsnCastTimeline` پخش‌کننده
استفاده می‌کند (بدون پخش در کنسول و بدون دخالت موتور)؛ از این رو یک فایل
cast داده‌شده روی Windows PowerShell 5.1 و PowerShell 7 و در هر
سیستم‌عاملی همیشه به متنی بایت‌به‌بایت یکسان تبدیل می‌شود.

## حالت‌های سرآیند

`-HeaderMode Standard` (پیش‌فرض) قاب Start-Transcript را تقلید می‌کند.
فیلدهای برگرفته از موتور بخشی از قالب asciicast نیستند. ضبط‌هایی که
`Start-InteractiveTranscript` ساخته است، بیشترِ آن‌ها (Username، Machine،
Process ID، PSVersion، PSEdition) را در بلوک `bsn` سرآیند cast حمل
می‌کنند و مبدل این فیلدها را به‌طور خودکار از آن پر می‌کند؛ برای سایر
فایل‌های cast خالی نوشته می‌شوند - رونوشت‌های واقعی هم فیلدهای خالی دارند.
مقدار RunAs User همیشه خالی است مگر اینکه `-RunAsUser` داده شود. هر یک از
این فیلدها را می‌توان با پارامتر خودش بازنویسی کرد (`-UserName`،
`-RunAsUser`، `-ComputerName`، `-ProcessId`، `-PSVersion`، `-Edition`).
مقدار Host Application از سرآیند cast به دست می‌آید (`command`، و در صورت
نبود، `env.SHELL`) و را می‌توان بازنویسی کرد.

```text
**********************
PowerShell transcript start
Start time: 20261108142301
Username:
RunAs User:
Machine:
Host Application: pwsh
Process ID:
PSVersion:
PSEdition:
**********************
Transcript started, output file is session01.txt

<session output: echoed commands interleaved with result text>

**********************
PowerShell transcript end
End time: 20261108142345
**********************
```

`-HeaderMode Bsn` قاب حسابرسی را دور همان رونوشت اضافه می‌کند:

```text
Session Id: bsn-1a2b3c4d5e6f
Recorded By: Bsn.Host 0.2.4
Terminal Size: 100x40
Cast File: C:\audit\session01.cast
Cast SHA256: 4c9feab0...
Exit Code: 0
```

مقدار `Cast SHA256` ثابت می‌کند متن از کدام cast رندر شده است؛ فیلد
`Exit Code` فقط در ضبط‌های v3 وجود دارد.

شناسهٔ نشست، وقتی موجود باشد همان شناسهٔ ضبط‌شده است (از بلوک `bsn`
سرآیند cast) و در غیر این صورت مقداری قطعی است که از هش cast به دست
می‌آید (`bsn-` به‌علاوهٔ دوازده نویسهٔ نخستِ شانزده‌گانی آن)؛ `-SessionId`
آن را بازنویسی می‌کند.

## وفاداری رندر

`-RenderMode Strip` (پیش‌فرض) رخدادهای خروجی (`o`) را به ترتیب خط زمانی به
هم متصل می‌کند، دنباله‌های فرار CSI/OSC/VT را حذف می‌کند و بازنویسی با
carriage return و backspace را حل می‌کند: نوارهای پیشرفت به قاب نهایی خود
فرومی‌ریزند (با باقی‌ماندهٔ خطوط قبلیِ بلندتر در جای خود، دقیقاً مثل یک
ترمینال واقعی). نشست‌های شلِ خط‌محور تمیز تبدیل می‌شوند، چون echo در
ConPTY/PTY متنِ تایپ‌شده را در جریان خروجی قرار می‌دهد - دقیقاً همان
چیزی که Start-Transcript دریافت می‌کند.

محدودیت مستندشده: برنامه‌های TUI تمام‌صفحه (vim، htop، TUI برنامهٔ
OpenCode) صفحه را با آدرس‌دهی مکان‌نما بازترسیم می‌کنند و در سطح Strip
بقایای ستونی به‌جا می‌گذارند. cast همان مدرک دقیق می‌ماند و با
`Show-InteractiveTranscript` پخش می‌شود؛ شاید یک سطح کامل شبیه‌سازی VT در
نسخه‌ای بعدی اضافه شود.

`-AnnotateCommands` رخدادهای کلیدهای ضبط‌شده (`i`) را به‌صورت خطوط
`> typed-text` در جای خود روی خط زمانی درج می‌کند - برای نشست‌هایی که با
`-RecordInput` ضبط شده‌اند و ورودی echo نشده بود (پیام‌های گذرواژه،
`Read-Host -AsSecureString`). در نشست‌هایی که echo دارند، دستورها دو بار
دیده می‌شوند.

## رمزگذاری و پایان‌های خط

فایل‌های واقعی Start-Transcript در Windows PowerShell 5.1 با UTF-16LE و در
PowerShell 7 با UTF-8 هستند. برون‌بری در عوض یکدست می‌کند: UTF-8 بدون BOM
با پایان خط CRLF در هر ویرایش و سیستم‌عامل. `-Encoding` آن را به ASCII،
Unicode (UTF-16LE با BOM)، BigEndianUnicode یا UTF32 تغییر می‌دهد.

## حریم خصوصی

ورودیِ echoشده در یک ضبط شامل هر چیزی است که تایپ شده، از جمله اطلاعات
محرمانه در پیام‌هایی که echo را خاموش نمی‌کنند؛ `-AnnotateCommands` علاوه
بر آن کلیدهای ضبط‌شده با `-RecordInput` را آشکار می‌کند. رونوشت همین
ویژگی را به ارث می‌برد - با فایل txt مثل خودِ cast رفتار کنید.
