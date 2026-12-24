---
_lang: fa-IR
---
# about_Bsn.Common

## توضیح کوتاه

توابع کمکی مشترکِ داخلی برای خانوادهٔ ماژول‌های `Bsn.*`.

## توضیح مفصل

ماژول `Bsn.Common` توابع کمکی‌ای را که هر ماژول `Bsn.*` به آن‌ها نیاز
دارد در خود جمع می‌کند تا فقط یک‌بار پیاده‌سازی شوند. این ماژول در حال
حاضر این موارد را ارائه می‌دهد:

- [`Get-BsnOperatingSystem`](Get-BsnOperatingSystem.md): مقدار enumی با نام
  `BsnOperatingSystem` (یکی از `Windows`، `Linux`، `macOS` یا `Unknown`) را
  با API بومی دات‌نت برای تشخیص پلتفرم برمی‌گرداند.

ماژول‌هایی از مخزن [BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons)
که به `Bsn.Common` نیاز دارند، آن را در `RequiredModules` اعلام می‌کنند و
هنگام بارگذاری ماژول خود، آن را وارد می‌کنند. `Bsn.Core` استثناست: تنها
پنجره‌ی راهنمای آن (`Get-BsnHelp -ShowWindow`) به آن نیاز دارد؛ به همین
دلیل آن را الزامی نمی‌کند و بدون آن بارگذاری می‌شود. پنجره، وقتی خواسته
شود، به دنبال `Bsn.Common` نسخه‌ی 0.1.3 یا جدیدتر می‌گردد و اگر پیدا نشود،
دلیلش را می‌گوید. این ماژول در PowerShell Gallery منتشر می‌شود تا
وابستگی برای کاربران نهایی حل شود:

```powershell
Install-Module -Name Bsn.Common
```

این ماژول یک جعبه‌ابزار برای کاربر نهایی نیست؛ وجودش برای این است که
ماژول‌های مصرف‌کننده (`Bsn.Host`، `Bsn.SystemManagement` و ماژول‌های آیندهٔ
`Bsn.*`) به‌جای نسخه‌های تکراری، از یک پیاده‌سازی آزمودهٔ مشترک استفاده
کنند.

## استفاده از enum بومی `BsnOperatingSystem`

این enum یک enum بومی PowerShell است که در `Bsn.Common.psm1` تعریف شده
است. کدِ دیگر ماژول‌ها می‌تواند پس از بارگذاری این ماژول، لفظ بدون
پیشوند `[BsnOperatingSystem]` را در بدنهٔ توابع و در محدودیت نوع
پارامترها به کار ببرد. این لفظ را هرگز داخل یک attribute نگذارید - به‌جای
آن شکل رشته‌ای `[OutputType('BsnOperatingSystem')]` را به کار ببرید، چون
اتصال attributeها در زمان کامپایل رخ می‌دهد و نمی‌تواند enumهای پویا را
بازشناسد.

## همچنین ببینید

- [`Get-BsnOperatingSystem`](Get-BsnOperatingSystem.md)
- [about_Bsn.Core](about_Bsn.Core.md)
- [about_Bsn.Host](about_Bsn.Host.md)
- [about_Bsn.SystemManagement](about_Bsn.SystemManagement.md)
