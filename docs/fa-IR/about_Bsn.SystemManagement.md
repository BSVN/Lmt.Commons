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

## همچنین ببینید

- [Suspend-Computer](Suspend-Computer.md)
- [about_Bsn.Common](about_Bsn.Common.md)
- `Stop-Computer`، `Restart-Computer`
