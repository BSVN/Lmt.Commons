---
_lang: fa-IR
---
# about_Bsn.SystemManagement

## توضیح کوتاه

cmdletهای مدیریت سیستم که مستقل از پلتفرم کار می‌کنند و جای خالیِ ماژول‌های
داخلی PowerShell را پر می‌کنند.

## توضیح مفصل

ماژول `Bsn.SystemManagement` cmdletهایی برای کارهای پایه‌ای مدیریت سیستم
ارائه می‌کند که PowerShell خودش آن‌ها را ندارد. این ماژول بخشی از خانوادهٔ
ماژول‌های BSN است که در مخزن
[BSVN/Lmt.Commons](https://github.com/BSVN/Lmt.Commons) نگه‌داری می‌شود.

نخستین cmdlet آن، [Suspend-Computer](Suspend-Computer.md)، رایانه را در
Windows، Linux و macOS به یک حالت کم‌مصرف (خواب یا خواب زمستانی) می‌برد.
این درخواست به تیم PowerShell پیشنهاد شد
([PowerShell#28164](https://github.com/PowerShell/PowerShell/issues/28164))
و طبق توصیهٔ گروه کاری Cmdletهای PowerShell، به‌جای یک cmdlet داخلی،
به‌صورت یک ماژول جامعه عرضه شد:

```powershell
Install-Module -Name Bsn.SystemManagement
```

## پشتیبانی از پلتفرم‌ها

| پلتفرم | خواب | خواب زمستانی |
|---|---|---|
| Windows | `SetSuspendState` (در powrprof.dll) | `SetSuspendState(hibernate: true)` |
| Linux | `systemctl suspend` (جایگزین: `loginctl`) | `systemctl hibernate` (نیازمند وضعیت `disk` در `/sys/power/state`) |
| macOS | `pmset sleepnow` | پشتیبانی نمی‌شود |

## رایانه‌های راه دور

[Suspend-Computer](Suspend-Computer.md) نام رایانه‌های راه دور را
می‌پذیرد و از طریق PowerShell remoting (با WinRM یا SSH) متصل می‌شود.
رایانهٔ مقصد باید remoting فعال داشته باشد؛ خودِ ماژول نیازی نیست روی
رایانهٔ راه دور نصب شود - عملِ تعلیق به‌صورت یک اسکریپت خودکفا به مقصد
فرستاده می‌شود.

## به‌روزرسانی راهنما

راهنمای این ماژول در دو فرهنگ عرضه می‌شود: `en-US` (انگلیسی) و `fa-IR`
(فارسی)، و می‌توان آن را از
[سایت راهنمای آنلاین](https://bsvn.github.io/Lmt.Commons/) دریافت کرد:

```powershell
Update-Help -Module Bsn.SystemManagement -UICulture en-US
Update-Help -Module Bsn.SystemManagement -UICulture fa-IR
```

راهنمای قابل‌به‌روزرسانی از Bsn.SystemManagement نسخه‌ی 0.3.1 آغاز می‌شود.
دستور `Update-Help` همهٔ نسخه‌های نصب‌شدهٔ یک ماژول را بررسی می‌کند و
نسخه‌های پیش از آن در manifest خود آدرسی برای راهنما ندارند: تا زمانی که
یکی از آن‌ها کنار نسخه‌ی جدیدتر نصب باشد، `Update-Help` برای کل ماژول
شکست می‌خورد، هرچند تازه‌ترین نسخه از آن پشتیبانی می‌کند، و پیام
*«The specified module does not support updatable help»* را می‌دهد.
دستور `Update-Module` نسخه‌های قدیمی‌تر را نگه می‌دارد؛ پس نخست آن‌ها را
حذف کنید:

```powershell
Get-InstalledModule Bsn.SystemManagement -AllVersions |
    Sort-Object Version -Descending | Select-Object -Skip 1 |
    Uninstall-Module
```

بدون `-AllVersions`، دستور `Get-InstalledModule` فقط تازه‌ترین نسخه را
فهرست می‌کند. اگر `Update-Help` پس از آن هم با همان پیام شکست بخورد،
یک نسخه‌ی قدیمی‌تر روی مسیر ماژول هست که PowerShellGet آن را نصب نکرده
است:
`Get-Module -ListAvailable Bsn.SystemManagement` همهٔ نسخه‌ها و محل هرکدام
را نشان می‌دهد؛ پوشهٔ نسخه‌ی قدیمی‌تر را دستی حذف کنید.

یک نشست، نسخه‌ای از ماژول را که پیش‌تر بارگذاری کرده نگه می‌دارد. پس از
`Update-Module`، پیش از خواندن راهنمای جدید، یک نشست تازه باز کنید یا
ماژول را از نشست حذف کنید (`Remove-Module Bsn.SystemManagement`).

## همچنین ببینید

- [Suspend-Computer](Suspend-Computer.md)
- [about_Bsn.Common](about_Bsn.Common.md)
- `Stop-Computer`، `Restart-Computer`
