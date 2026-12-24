---
_lang: fa-IR
---
# Get-BsnHelp

راهنمای PowerShell را در فرهنگ رابط کاربریِ (زبانِ) انتخابی نشان می‌دهد.

`Get-BsnHelp` cmdlet بومی `Get-Help` را در بر می‌گیرد و یک پارامتر به آن
اضافه می‌کند: `-UICulture`. بدون آن، رفتار `Get-BsnHelp` دقیقاً مثل
`Get-Help` است. با آن، محتوای راهنما به‌جای فرهنگ رابط کاربریِ نشست جاری،
در آن فرهنگ پیدا می‌شود.

PowerShell راهنما را در پوشه‌هایی نگه می‌دارد که به نام فرهنگ‌ها هستند
(`en-US`، `nl-NL`، `de-DE` و ...) و آن را با `Update-Help -UICulture` نصب
می‌کند. `Get-Help` بومی همیشه پوشهٔ فرهنگ رابط کاربریِ خودِ نشست را
می‌خواند، پس راهنمایی که به زبان دیگری وجود دارد بدون تغییر فرهنگ کل
نشست نمایش داده نمی‌شود. `Get-BsnHelp` این شکاف را پر می‌کند تا زمانی که
همان پارامتر در خود `Get-Help` پیاده شود
([PowerShell/PowerShell#28384](https://github.com/PowerShell/PowerShell/issues/28384)).

## راهنما باید برای یک فرهنگ وجود داشته باشد

در زمان نگارش، راهنمایی که مایکروسافت برای خودِ ماژول‌های PowerShell
منتشر می‌کند **فقط انگلیسی** است (`Update-Help` برای آن‌ها فقط `en-US` ارائه
می‌دهد)، هم در Windows PowerShell 5.1 و هم در PowerShell 7.

`-UICulture` برای ماژول‌ها و اسکریپت‌هایی است که راهنمای خود را در بیش از
یک فرهنگ عرضه می‌کنند؛ برای مثال، ماژول‌هایی که در سازمان شما نوشته
شده‌اند. در مثال‌های زیر، *Contoso* نماد هر ماژولی از این دست است.

خودِ ماژول‌های `Bsn.*` راهنمای خود را در یک فرهنگ دوم، فارسی (`fa-IR`)،
عرضه می‌کنند: موضوع‌های about_ و راهنمای دستورهایشان به شکل فایل‌های
راهنمای XML (MAML) که از صفحه‌های فارسی cmdlet همین سایت ساخته شده‌اند.
`Get-BsnHelp about_Bsn.Core -UICulture fa-IR` اولی را نشان می‌دهد و
`Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` دومی را.

## `-UICulture` بر چه چیزهایی اثر می‌گذارد

- موضوع‌های `about_` که در پوشه‌های فرهنگ وجود دارند.
- راهنمای دستورِ ماژول‌هایی که فایل‌های راهنمای XML (MAML) را در پوشه‌های
  فرهنگ عرضه می‌کنند.
- راهنمای XML یک اسکریپت، وقتی اسکریپت فایل راهنمای خود را با یک کامنت
  `.EXTERNALHELP` مشخص کند و آن فایل در پوشهٔ فرهنگی کنار اسکریپت وجود
  داشته باشد.

آنچه تغییر نمی‌کند: راهنمای comment-based دقیقاً یک زبان دارد و `Get-Help`
آن را بر فایل راهنمای XML یک پوشهٔ فرهنگ مقدم می‌داند. از این رو دستوری که
راهنمای آن به‌صورت کامنت در فایل اسکریپتش نوشته شده است - که ماژول‌های
`Bsn.*` دستورهای خود را این‌طور مستند می‌کنند - وقتی از `Get-Help`
می‌پرسید در هر فرهنگی همان متن را نشان می‌دهد. `Get-BsnHelp` این محدودیت
را برای دستوری از ماژولی کنار می‌گذارد که در کنار راهنمای comment-based،
راهنمای XML هم عرضه می‌کند: نشست راهنما یک کپی از ماژول بدون بلوک‌های
کامنت می‌گیرد و دستور را در آن پیدا می‌کند، پس راهنمای XML آن فرهنگ نشان
داده می‌شود. دستوری که فقط با کامنت مستند شده، در هر فرهنگی همان راهنمای
comment-based را نشان می‌دهد.

موتور به روش معمول بازمی‌گردد: اول فرهنگ خواسته‌شده، بعد فرهنگ والد آن و
در پایان `en-US` و `en`. درخواست `nl-BE` بدون راهنمای هلندی (بلژیک)،
راهنمای هلندی را اگر وجود داشته باشد نشان می‌دهد و در غیر این صورت راهنمای
انگلیسی را.

## نحو

```powershell
Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] [-Full] [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Detailed [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Examples [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -Parameter <string[]> [<CommonParameters>]

Get-BsnHelp [[-Name] <string>] [-UICulture <CultureInfo>] [-Path <string>]
            [-Category <string[]>] [-Component <string[]>] [-Functionality <string[]>]
            [-Role <string[]>] -ShowWindow [<CommonParameters>]
```

`-Online` ارسال نمی‌شود: راهنما را روی وب و بیرون از کنسول باز می‌کند. برای
آن از `Get-Help` استفاده کنید. `-ShowWindow` ارسال می‌شود و برای راهنمایی
که از راست به چپ خوانده می‌شود پنجرهٔ مخصوص خود را دارد (پایین را ببینید).

## پارامترها

- **Name** - دستور یا موضوع راهنمایی که باید نشان داده شود. بدون آن،
  `Get-BsnHelp` نمای کلیِ سیستم راهنما را نشان می‌دهد. ورودی خط لوله را،
  هم به‌واسطهٔ مقدار و هم به‌واسطهٔ نام خاصیت، می‌پذیرد. تکمیل خودکار با
  کلید Tab همان را پیشنهاد می‌دهد که برای `Get-Help` پیشنهاد می‌شود:
  دستورها، فایل‌های اسکریپت و موضوعات about_.
- **UICulture** - فرهنگ رابط کاربری برای نمایش راهنما؛ برای مثال `nl-NL`،
  `de-DE` یا `en-US`. `-Language` نام مستعار آن است. درخواستِ همان فرهنگ
  رابط کاربریِ نشست جاری، با مشخص نکردن آن یکی است.
- **Path** - مسیر provider برای نمایش راهنمای مخصوص هر provider؛ همان‌طور
  که در `Get-Help Get-Item -Path Cert:` می‌بینید. این همان پارامتر `-Path`
  در `Get-Help` است.
- **Category** - جستجو را به دسته‌بندی‌های راهنمای داده‌شده محدود می‌کند.
  این همان پارامتر `-Category` در `Get-Help` است؛ خود `Get-Help` مقدارها را
  اعتبارسنجی می‌کند، پس دسته‌بندی‌های پذیرفته‌شده همان‌هایی هستند که در
  نسخهٔ PowerShell در حال استفاده وجود دارند و تکمیل خودکار با Tab همان‌ها
  را پیشنهاد می‌دهد.
- **Component**، **Functionality**، **Role** - فقط راهنمایی را نشان می‌دهند
  که مقدار component، functionality یا roleِ داده‌شده را دارد. اینها
  پارامترهای `-Component`، `-Functionality` و `-Role` در `Get-Help` هستند.
- **Full** - مقالهٔ کامل راهنما را نشان می‌دهد، از جمله توضیح پارامترها و
  مثال‌ها.
- **Detailed** - توضیح پارامترها و مثال‌ها را به نمایش پایهٔ راهنما اضافه
  می‌کند.
- **Examples** - فقط بخش‌های Name، Synopsis و Examples را نشان می‌دهد.
- **Parameter** - فقط راهنمای تفصیلی پارامترهای داده‌شده را نشان می‌دهد.
  کاراکترهای عام (wildcard) مجازند. در هر نسخهٔ PowerShell می‌توان چند
  پارامتر را یک‌جا داد: جایی که `Get-Help` در هر فراخوانی فقط یک نام
  پارامتر می‌گیرد (Windows PowerShell 5.1)، نام‌ها یکی پس از دیگری جستجو
  می‌شوند.
- **ShowWindow** - راهنما را در پنجره‌ای جدا نشان می‌دهد، برای خواندن و
  جستجو. همان `-ShowWindow` در `Get-Help` است، آن‌جا هم در مجموعهٔ پارامترِ
  مخصوص خودش: نمی‌توان آن را با `-Full`، `-Detailed`، `-Examples`،
  `-Parameter` یا `-Online` به‌کار برد. اینکه کدام پنجره است: در Windows،
  برای راهنمایی که از راست به چپ خوانده می‌شود، پنجرهٔ `Bsn.Core` (پایین را
  ببینید)، در PowerShell 7.6 و بعد از آن؛ برای راهنمای دیگر پنجرهٔ `Get-Help`،
  که Windows PowerShell 5.1 آن را فقط از ISE باز می‌کند. در Linux پنجرهٔ
  `Bsn.Core` هر راهنمایی را نشان می‌دهد: به PowerShell 7.6 یا جدیدتر، به
  GTK 4.12 یا جدیدتر و به یک نمایشگر نیاز دارد. در macOS، و در نشستی که
  هیچ‌یک از این‌ها را ندارد، `Get-BsnHelp` آن را رد می‌کند و دلیل را می‌گوید.

## پنجره‌ای برای راهنمایی که از راست به چپ خوانده می‌شود

پنجرهٔ `Get-Help -ShowWindow` همه‌چیز را از چپ به راست می‌چیند: کل راهنما
را، به هر زبانی که باشد، در یک پاراگراف می‌گذارد. برای راهنمایی که از راست
به چپ خوانده می‌شود، مثل فارسی، `Get-BsnHelp` به‌جای آن پنجرهٔ خودش را باز
می‌کند، چیده‌شده خط به خط:

- خطی که متن فارسی دارد از راست شروع می‌شود و همان‌جا می‌شکند؛
- عنوان یک بخش، نحو، یک مثال و هر خطی که فقط انگلیسی است از چپ شروع
  می‌شود؛
- خودِ پنجره همان‌طور می‌ماند که هست، با کادری برای جستجو که دقیقاً خودِ
  موارد پیدا‌شده را در متن نشانه‌گذاری می‌کند و از یکی به دیگری می‌رود؛ متن را
  می‌توان انتخاب و کپی کرد.

راهنما تصمیم می‌گیرد، نه فرهنگی که خواسته‌اید: با درخواست `fa-IR`، دستوری
که راهنمای فارسی ندارد به انگلیسی برمی‌گردد و راهنمای انگلیسی پنجرهٔ
`Get-Help` را می‌گیرد.

```powershell
Get-BsnHelp about_Bsn.Core -UICulture fa-IR -ShowWindow
```

موضوع about فارسی در آن پنجره، در PowerShell 7.6 و بعد از آن، در Windows و
در Linux. بدون `-UICulture` فرهنگ نشست تصمیم می‌گیرد: در نشستی که فرهنگ رابط
کاربری‌اش از راست به چپ است، همین پنجره برای راهنمای فارسی‌ای باز می‌شود که
`Get-Help` خودش پیدا می‌کند. در Windows PowerShell 5.1 `-ShowWindow` همانِ
`Get-Help` است، به هر زبانی که راهنما باشد.

در Linux دستور `Get-Help` `-ShowWindow` ندارد، پس آن‌جا این پنجره هر راهنمایی
را نشان می‌دهد، انگلیسی هم. به GTK 4.12 یا جدیدتر و به یک نمایشگر نیاز دارد:
در نشستی از راه SSH بدون نمایشگر فرستاده‌شده چیزی برای باز کردن پنجره روی آن
نیست، و `Get-BsnHelp` به‌جای شکست، این را می‌گوید. در macOS `Get-BsnHelp`
پنجره‌ای باز نمی‌کند. این پنجره یک پنجرهٔ .NET MAUI است: روی WPF در Windows و
روی GTK 4 در Linux. درخواست دادن پنجره به `Get-Help` در Linux و macOS در
[PowerShell/PowerShell#28683](https://github.com/PowerShell/PowerShell/issues/28683)
پیگیری می‌شود.

پنجره با کلید Escape و با کنسولی که آن را باز کرده بسته می‌شود. درخواست چیدنِ
پنجرهٔ `Get-Help` به این شکل در خودِ موتور، در
[PowerShell/PowerShell#28682](https://github.com/PowerShell/PowerShell/issues/28682)
پیگیری می‌شود.

## خروجی‌ها

`System.Management.Automation.PSObject` - شیءهای راهنمایی که `Get-Help`
برای همان آرگومان‌ها برمی‌گرداند، با همهٔ خاصیت‌هایشان.

## مثال‌ها

```powershell
Get-BsnHelp Get-ChildItem
```

همانند `Get-Help Get-ChildItem`: راهنما در فرهنگ رابط کاربریِ نشست.

```powershell
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

راهنمای یک دستور به هلندی، بدون تغییر فرهنگ رابط کاربریِ نشست. این ماژول
راهنمای هلندی خود را در پوشهٔ `nl-NL` دارد. برای ماژولی بدون راهنمای
هلندی، راهنمای انگلیسی نشان داده می‌شود.

```powershell
Get-BsnHelp about_ContosoBackup -Language de-DE
```

موضوع `about_ContosoBackup` به آلمانی، با استفاده از نام مستعار
`-Language`.

```powershell
Update-Help -Module ContosoReporting -UICulture nl-NL
Get-BsnHelp Get-ContosoReport -UICulture nl-NL
```

راهنمای هلندی ماژولی را که آن را منتشر کرده نصب می‌کند و بعد نشانش
می‌دهد. `Get-Help` به‌تنهایی راهنما را همچنان در فرهنگ رابط کاربریِ نشست
نشان می‌داد.

```powershell
Get-BsnHelp Get-ContosoReport -UICulture nl-NL -Examples
```

فقط مثال‌ها را، به هلندی، نشان می‌دهد.

```powershell
Get-Command -Name '*-BsnTranscript' | Get-BsnHelp
```

راهنمای هر دستوری را که خط لوله می‌رساند، به‌واسطهٔ نام خاصیت، نشان
می‌دهد.

```powershell
Get-BsnHelp .\build.ps1 -UICulture nl-NL -Full
```

راهنمای کامل یک اسکریپت به هلندی، وقتی اسکریپت فایل راهنمای خود را با یک
کامنت `.EXTERNALHELP` مشخص کند و آن فایل در پوشهٔ فرهنگی کنار اسکریپت
وجود داشته باشد (`nl-NL\build.ps1-help.xml`).

## نکات

- `-Online` ارسال نمی‌شود: راهنما را روی وب و بیرون از کنسول باز می‌کند.
  برای آن از `Get-Help` استفاده کنید.
- `-ShowWindow` برای راهنمایی که از چپ به راست خوانده می‌شود همان پنجرهٔ
  `Get-Help` است، در PowerShell 7 در Windows. Windows PowerShell 5.1 آن پنجره
  را فقط از ISE باز می‌کند و پنجرهٔ `Bsn.Core` را ندارد: پس آن‌جا `-ShowWindow`
  دقیقاً همان `-ShowWindow` در `Get-Help` است. راهنمایی که از راست به چپ خوانده
  می‌شود در PowerShell 7.6 و بعد از آن پنجرهٔ `Bsn.Core` را می‌گیرد (بالا را
  ببینید)، و در Linux هر راهنمایی آن را می‌گیرد.
- نوشته‌های `$PSDefaultParameterValues` که برای `Get-Help` نوشته شده‌اند به
  `Get-BsnHelp` اعمال نمی‌شوند. کلیدهای مربوط به `Get-BsnHelp` اعمال
  می‌شوند، که زبان پیش‌فرض نشست را تعیین می‌کند:

  ```powershell
  $PSDefaultParameterValues['Get-BsnHelp:UICulture'] = 'nl-NL'
  ```

## نحوهٔ کار

جستجوی مخصوص یک فرهنگ در نشست شما اجرا نمی‌شود. موتور راهنما فایل
راهنمایی را که برای یک دستور پیدا کرده روی شیء دستور ثبت می‌کند و در
جستجوهای بعدی، هر فرهنگی که آن لحظه حاکم باشد، از همان فایل استفاده
می‌کند. تغییر فرهنگِ خودِ نشست بنابراین پس از نخستین جستجو راهنمای کهنه
برمی‌گرداند و `Get-Help` را تا پایان نشست در خدمت زبان اشتباه باقی
می‌گذارد.

`Get-BsnHelp` چنین جستجویی را در یک **نشست راهنما**ی جداگانه اجرا
می‌کند: یک runspace مستقل در همان فرایند، یکی برای هر فرهنگ. نشست‌های
راهنما با حذف `Bsn.Core` بسته می‌شوند.

- ماژول‌هایی که از مسیر ماژول‌های PowerShell وارد کرده‌اید، به‌طور خودکار
  در نشست راهنما پیدا می‌شوند.
- ماژولی که از جای دیگری وارد کرده‌اید (برای مثال یک کپی از سورس) از
  طریق مسیرش در آن نشست در دسترس قرار می‌گیرد. نشست راهنما وقتی چنین
  ماژولی را دوباره وارد کنید از نو ساخته می‌شود، پس فایل‌های راهنمای
  ویرایش‌شده پس از یک `Import-Module -Force` دیده می‌شوند.
- نامی که نشست راهنما اصلاً نمی‌بیند - مثل تابعی که فقط در نشست شما وجود
  دارد - در نشست شما جستجو می‌شود.

## حالت‌های زبانی محدود

در حالت زبانی محدود (`ConstrainedLanguage`، که یک سیاست اسکریپت سراسری
می‌تواند تحمیل کند) PowerShell اجازه نمی‌دهد یک ماژول نشست راهنما بسازد.
در این حالت `Get-BsnHelp` بدون `-UICulture` مثل `Get-Help` کار می‌کند و
`-UICulture` برای فرهنگ دیگر گزارش می‌دهد که نمی‌تواند فرهنگ را عوض کند:

```powershell
Get-BsnHelp : Get-BsnHelp cannot show help in UI culture 'nl-NL' in this
session. A culture-specific lookup needs a help session of its own, and the
language mode of this module (ConstrainedLanguage) does not allow creating
one. Without -UICulture, Get-BsnHelp works like Get-Help here.
```

پنجرهٔ `Bsn.Core` هم در این حالت بارگذاری نمی‌شود، پس آن‌جا `-ShowWindow` در
Windows پنجرهٔ خودِ `Get-Help` است، که همه‌چیز را از چپ به راست می‌چیند، و در
Linux که `Get-Help` آن را ندارد رد می‌شود.

## همچنین ببینید

- [about_Bsn.Core](about_Bsn.Core.md)
- [about_Bsn.Common](about_Bsn.Common.md)
- [Get-BsnOperatingSystem](Get-BsnOperatingSystem.md)
