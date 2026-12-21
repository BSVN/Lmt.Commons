---
_lang: fa-IR
---
# ماژول‌های PowerShell خانوادهٔ Bsn

**ITNOA**

راهنمای آنلاینِ خانوادهٔ ماژول‌های **Bsn.\*** که از مخزن
[BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons) در
[PowerShell Gallery](https://www.powershellgallery.com/) منتشر می‌شود - یک
مخزن با تعداد زیادی ماژول که هر کدام نسخهٔ مستقل دارند، به سبک
azure-powershell.

این صفحه‌ها همان مستندات راهنمایی هستند که همراه هر ماژول عرضه می‌شوند:
اجرا کردن دستور راهنما روی سیستم شما همین محتوا را نشان می‌دهد. موضوع‌های
about_ به فارسی در خودِ ماژول‌ها هم هستند و بدون نصب چیزی جز خود ماژول
خوانده می‌شوند: `Get-BsnHelp about_Bsn.Core -UICulture fa-IR`. صفحه‌های
cmdlet هم به فارسی همراه ماژول‌ها هستند، به شکل فایل‌های راهنمای XML
(MAML): `Get-BsnHelp Suspend-Computer -UICulture fa-IR -Full` همان صفحهٔ
فارسی را در کنسول نشان می‌دهد (به انگلیسی، `Get-Help Suspend-Computer`
راهنمای comment-based دستور را نشان می‌دهد). این سایت فقط
مطالعهٔ همهٔ آن‌ها را بدون نصب هیچ چیزی ممکن می‌کند. سایت برای هر تگ انتشار
یک مجموعه مستندات به‌همراه `main` دارد - برای جابه‌جایی، از انتخاب‌گر نسخه
در سربرگ صفحه استفاده کنید. مستندات `main` می‌توانند تغییری را توصیف کنند
که هنوز روی گالری نیست؛ ریشهٔ سایت همیشه آخرین انتشار را ارائه می‌کند.

## ماژول‌ها

| ماژول | توضیح | مرجع cmdletها |
|---|---|---|
| [Bsn.Common](about_Bsn.Common.md) | توابع کمکی مشترک برای خانواده | [Get-BsnOperatingSystem](Get-BsnOperatingSystem.md) |
| [Bsn.Core](about_Bsn.Core.md) | `Get-Help` در فرهنگ رابط کاربریِ (زبانِ) انتخابی: `Get-BsnHelp` پارامتر `-UICulture` را به `Get-Help` اضافه می‌کند | [Get-BsnHelp](Get-BsnHelp.md) |
| [Bsn.Host](about_Bsn.Host.md) | ضبط نشست ترمینال، از جمله برنامه‌های TUI تمام‌صفحه (asciicast v2/v3، رندر اختیاری GIF/WebM/MP4) | [Start-InteractiveTranscript](Start-InteractiveTranscript.md)، [Stop-InteractiveTranscript](Stop-InteractiveTranscript.md)، [Show-InteractiveTranscript](Show-InteractiveTranscript.md) |
| [Bsn.SystemManagement](about_Bsn.SystemManagement.md) | مدیریت پایه‌ای سیستم که PowerShell خودش ندارد | [Suspend-Computer](Suspend-Computer.md) |

## نصب

```powershell
Install-Module -Name Bsn.SystemManagement -Scope CurrentUser
Install-Module -Name Bsn.Host -Scope CurrentUser
Install-Module -Name Bsn.Core -Scope CurrentUser
```

`Bsn.Common` به‌عنوان وابستگیِ `Bsn.Host` و `Bsn.SystemManagement` به‌طور
خودکار نصب می‌شود. `Bsn.Core` هیچ وابستگی‌ای ندارد.

## شروع سریع

خواب یا خواب زمستانی: یک رایانه را به‌صورت محلی یا از راه دور با
PowerShell remoting به حالت تعلیق می‌برد.

```powershell
Suspend-Computer -WhatIf
Suspend-Computer -Hibernate -Force
'PC-07', 'PC-12' | Suspend-Computer -Confirm:$false
```

ضبط یک نشست تعاملی، از جمله برنامه‌های TUI مانند vim یا htop. با
`Start-InteractiveTranscript` وارد نشست ضبط‌شده می‌شوید و با `exit` از آن
خارج می‌شوید.

```powershell
Start-InteractiveTranscript
Start-InteractiveTranscript -Command 'nmtui' -Path .\demo.cast
```

پخش یک ضبط در کنسول (یا با `asciinema play .\demo.cast`):

```powershell
Show-InteractiveTranscript .\demo.cast -Speed 4 -IdleTimeLimit 2
```

بازبینی ضبط در پخش‌کنندهٔ تعاملی: مکث، پرش، سرعت و پخش دوباره

```powershell
Show-InteractiveTranscript .\demo.cast -Player
Show-InteractiveTranscript .\audit\session01.cast -Start 00:10:00 -End 00:12:30
```

خواندن راهنما به زبان دیگر، بدون تغییر فرهنگ نشست (برای ماژول‌ها و
اسکریپت‌هایی که راهنمای خود را در چند فرهنگ عرضه می‌کنند):

```powershell
Get-BsnHelp about_Bsn.Host -UICulture fa-IR
```

## زبان‌ها

این راهنما به دو زبان عرضه می‌شود: فارسی (همین مجموعه) و
[English](../index.md). برای جابه‌جایی بین آن‌ها، از انتخاب‌گر زبان در سربرگ
صفحه استفاده کنید؛ هر صفحه، همان صفحه را در زبان دیگر باز می‌کند.

## مشارکت

- سورس و ردیابی issueها: [BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons)
- راهنمای مشارکت: [CONTRIBUTING.md](https://github.com/BSVN/Lmt.Commons/blob/main/CONTRIBUTING.md) (به انگلیسی)
- مجوز: [GPL-3.0](https://github.com/BSVN/Lmt.Commons/blob/main/LICENSE)
