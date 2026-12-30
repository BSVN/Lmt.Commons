---
_lang: fa-IR
---
# Start-InteractiveTranscript

یک نشست تعاملی ترمینال را - از جمله برنامه‌های TUI تمام‌صفحه مانند
sconfig، vim، htop یا nmtui - در یک فایل asciicast v2/v3 قابل‌پخش ضبط
می‌کند.

ضبط نشست ترمینال در سطح میزبان برای PowerShell. درخواست
[PowerShell#28353](https://github.com/PowerShell/PowerShell/issues/28353)
را با معنای پارامترها و قالبِ
[PowerShell-RFC#421](https://github.com/PowerShell/PowerShell-RFC/pull/421)
و در سطح ماژول پیاده‌سازی می‌کند.

## cmdletها

| cmdlet | کاربرد |
|---|---|
| `Start-InteractiveTranscript` | ضبط یک نشست تعاملی (از جمله برنامه‌های TUI) در asciicast v2 یا v3 |
| `Stop-InteractiveTranscript` | نهایی کردن ضبط از داخل نشست ضبط‌شده |
| `Show-InteractiveTranscript` | پخش یک ضبط در کنسول (معادل `asciinema play` و بومی در PowerShell؛ همراه با یک پخش‌کنندهٔ تعاملی اختیاری: مکث، پرش و کلیدهای سرعت) |

## گردش کار شروع / توقف

با `Start-InteractiveTranscript` وارد نشست ضبط‌شده شوید. هر چیزی که درون آن
اجرا کنید - حتی یک برنامهٔ TUI تمام‌صفحه - ضبط می‌شود. در پایان،
`Stop-InteractiveTranscript` را اجرا کنید یا فقط `exit` را تایپ کنید:

```powershell
Start-InteractiveTranscript
sconfig
<هر چیز دیگری>
Stop-InteractiveTranscript
```

دستور یا شلِ ضبط‌شده داخل یک شبه‌ترمینال اجرا می‌شود؛ هر چیزی داخل آن
دریافت می‌شود. در Windows، `pwsh` ضبط‌شده ماژول `Bsn.Host` را به‌طور خودکار
وارد می‌کند تا `Stop-InteractiveTranscript` در ضبط در دسترس باشد؛ `exit`
همه‌جا کار می‌کند. Ctrl+C ضبط را لغو می‌کند ولی cast قابل‌پخش می‌ماند.

- ضبطِ محدود به یک دستور: ضبط با پایان یافتن دستور تمام می‌شود.

  ```powershell
  Start-InteractiveTranscript -Command 'vim notes.txt' -Path .\notes.cast -Force
  ```

- اعلانِ آگاه از ضبط در شل تودرتو (فقط Windows، اختیاری):

  ```powershell
  Start-InteractiveTranscript -ShowRecordingIndicator
  ```

- خروجی asciicast v3 (طبق پیش‌نویس جاری RFC 421: رخدادهای فاصله، شیء `term`
  در سرآیند و رخداد خروج `x` در انتها):

  ```powershell
  Start-InteractiveTranscript -Command 'nmtui' -Path .\demo\intro.cast -CastVersion 3
  ```

- فشرده‌سازی بیکاری همراه با یک ویدیوی رندرشده (به `agg` و `ffmpeg` نیاز
  دارد):

  ```powershell
  Start-InteractiveTranscript -Command 'nmtui' -Path .\demo\intro -RecordingFormat WebM -RecordIdleTimeLimit 5
  ```

- **RecordingFormat** - قالب خروجی نهایی، با نوع enum `BsnRecordingFormat`
  (نام‌های `Asciicast`/`Gif`/`WebM`/`Mp4` دقیقاً مثل رشته‌های قبلی مقید
  می‌شوند؛ پیش‌فرض `Asciicast`). `Gif` با
  [`agg`](https://github.com/asciinema/agg) رندر می‌شود و `WebM`/`Mp4` علاوه
  بر آن با `ffmpeg` کدگذاری می‌شوند؛ نبودِ ابزارها به یک هشدار تنزل می‌یابد
  و cast سالم می‌ماند (قرارداد تنزل در RFC).
- **CastVersion** - `2` (پیش‌فرض، بیشترین سازگاری با پخش‌کننده‌ها) یا `3`
  (مطابق پیش‌نویس جاری RFC 421: فاصله‌های زمانی هر رخداد با دقت
  میلی‌ثانیه، شیء `term` در سرآیند، رخداد خروج `x`).
  `Show-InteractiveTranscript` هر دو را می‌خواند.
- **ShowRecordingIndicator** - اعلان اختیاریِ آگاه از ضبط در شل تودرتو
  (نماد نقطه + `REC PS <path>> `)؛ فقط Windows و فقط در حالت شل تعاملی.

پخش:

```powershell
Show-InteractiveTranscript -Path .\audit\session01.cast
Show-InteractiveTranscript -Path .\audit\session01.cast -Speed 4 -IdleTimeLimit 2
asciinema play .\audit\session01.cast      # سازگاری با اکوسیستم
```

## موتورها و پشتیبانی از پلتفرم‌ها

| پلتفرم | موتور | زمان‌بندی |
| --- | --- | --- |
| Windows | شبه‌کنسول ConPTY از طریق `lib/Bsn.Host.dll` کامپایل‌شده (Windows 10 نسخهٔ 1809 به بعد؛ پیش از ضبط بررسی می‌شود و خطای روشنی می‌دهد) | دقیق، به‌ازای هر قطعه |
| Linux | `script(1)` (با `--log-timing` از util-linux) | دقیق، به‌ازای هر قطعه |
| macOS | `script(1)` (از BSD) | تقریبی، به‌ازای هر خط |

تغییر اندازهٔ کنسول به شبه‌کنسول منتقل و به‌صورت رخدادهای `r` ضبط
می‌شود. `-RecordInput` کلیدهای فشرده‌شده را به‌صورت رخدادهای `i` ضبط
می‌کند (پیش‌فرض خاموش است - می‌تواند اطلاعات محرمانه را ضبط کند؛ این
واقعیت در سرآیند cast ثبت می‌شود؛ در این نسخه فقط Windows).

ضبط روی Windows PowerShell 5.1 و روی PowerShell 7.6 یا بالاتر اجرا
می‌شود. روی PowerShell 7.0 تا 7.5، `Start-InteractiveTranscript` پیش از
ضبط هر چیزی با پیامی که دلیل را می‌گوید شکست می‌خورد؛ cmdletهایی که
ضبط‌ها را می‌خوانند، پخش و تبدیل می‌کنند، آنجا همچنان کار می‌کنند.

## فرادادهٔ حسابرسی در لحظهٔ ضبط

هر ضبط، زمینهٔ نشست را در لحظهٔ ضبط و زیر کلید `bsn` در سرآیند cast ثبت
می‌کند: یک `session_id` از نوع GUID که با شروع ضبط ساخته می‌شود، نسخهٔ
ماژول ضبط‌کننده در `recorded_by`، `host`، `user`، هویت اجرا `runas_user`،
`pid` و مقادیر `psversion`/`psedition` همان PowerShellی که ضبط را انجام
داده است.
مشخصات asciicast کلیدهای ناشناختهٔ سرآیند را قابل‌نادیده‌گرفتن می‌داند،
پس چنین فایل‌هایی کاملاً با اکوسیستم سازگار می‌مانند (`asciinema` آن‌ها
را دست‌نخورده پخش می‌کند). مصرف‌کننده‌های پایین‌دست زمینهٔ نشست را از
خودِ ضبط به دست می‌آورند: [ConvertTo-BsnTranscript](ConvertTo-BsnTranscript.md)
فیلدهای سرآیند Start-Transcript را به‌طور خودکار پر می‌کند و
[Export-BsnAuditLog](Export-BsnAuditLog.md) و
[ConvertTo-BsnAuditRecord](ConvertTo-BsnAuditRecord.md) بلوک نشستِ
رکوردهای خود را - دیگر نه فیلدهای خالیِ who/where و نه پارامترهای دستی.

در Windows، رمزگذاری خروجی کنسول برای مدت ضبط موقتاً به UTF-8 تغییر
می‌کند و بعد بازمی‌گردد (همان انضباطِ بازگرداندنِ حالت، که نمای زندهٔ
پروکسی هم رعایت می‌کند - issue #5)؛ دستور یا شلِ ضبط‌شده داخل یک
شبه‌ترمینال اجرا می‌شود و هر چیزی داخل آن دریافت می‌شود.

## رفتار صفحهٔ کد کنسول

در Windows، نشست ضبط‌شده زیر صفحهٔ کد UTF-8 کنسول اجرا می‌شود (معادل
برنامه‌ای `chcp 65001` از طریق `[Console]::OutputEncoding`/`InputEncoding`)
و موتور برای مدت ضبط، صفحهٔ کد خروجی کنسولِ فراخوان را موقتاً به UTF-8
می‌برد و بعد بازمی‌گرداند. این کار نمای زندهٔ TUIهایی که بایت می‌نویسند
(OpenCode و دیگر برنامه‌های Go/Node) را حتی در کنسول‌های با صفحهٔ کد OEM
مانند cmd یا میزبان Windows PowerShell 5.1 از ناهمخوانیِ رمزگذاری CP437
نگه می‌دارد - خودِ فایل cast در هر صورت UTF-8 است.

## چرا نشست بیرونی مثل Start-Transcript ضبط نمی‌شود؟

PowerShell هیچ hook، رخداد یا مدیریت‌کنندهٔ **عمومی** برای رهگیری
ورودی/خروجی کنسول میزبان در سطح API سی‌شارپ در اختیار نمی‌گذارد؛ ترافیک
`CONIN$`/`CONOUT$`/`/dev/tty` نشست جاری فقط از خودِ فرایند میزبان قابل
دسترس است (RFC 421 دقیقاً همین را و درون خود موتور پیشنهاد می‌کند).
نشست تودرتوی ضبط‌شده نزدیک‌ترین چیزی است که یک ماژول PowerShell Gallery
می‌تواند ارائه دهد.

## محدودیت‌ها

- ضبط به Windows PowerShell 5.1 یا PowerShell 7.6 یا بالاتر نیاز دارد؛ روی
  PowerShell 7.0 تا 7.5 این cmdlet با پیامی که همین را می‌گوید شکست
  می‌خورد (بخش «موتورها و پشتیبانی از پلتفرم‌ها» را ببینید).
- `-RecordInput` در این نسخه فقط در Windows کار می‌کند.
- وقتی pwsh فراخوان، ورودی/خروجی استانداردش را تغییر مسیر داده باشد
  (CI، ابزارهای اسکریپت‌شده)، هشداری صادر می‌شود: ممکن است Windows خروجی
  فرایند ضبط‌شده را از کنار شبه‌کنسول عبور دهد. از یک ترمینال تعاملی
  اجرا کنید.
- ضبط ورودی در Unix هنوز پشتیبانی نمی‌شود (در صورت درخواست، هشدار داده
  می‌شود).
