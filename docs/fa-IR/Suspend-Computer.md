---
_lang: fa-IR
---
# Suspend-Computer

یک یا چند رایانه را به یک حالت کم‌مصرف (خواب یا خواب زمستانی) می‌برد.

`Suspend-Computer` خانوادهٔ `*-Computer` را برای مدیریت چرخهٔ تغذیه
(`Stop-Computer`، `Restart-Computer`) با حالتِ غایبِ تعلیق کامل می‌کند. این
دستور به تیم PowerShell پیشنهاد شد
([PowerShell#28164](https://github.com/PowerShell/PowerShell/issues/28164))؛
گروه کاری Cmdletها توصیه کرد که به‌جای یک cmdlet داخلی، به‌صورت یک ماژول
جامعه روی PowerShell Gallery عرضه شود، و `Bsn.SystemManagement` دقیقاً همین
است.

## نحو

```powershell
Suspend-Computer [[-ComputerName] <string[]>] [-Hibernate] [-Force]
                 [-After <int>] [-WhatIf] [-Confirm]
```

## پشتیبانی از پلتفرم‌ها

| پلتفرم | خواب | خواب زمستانی |
| --- | --- | --- |
| Windows | `SetSuspendState` (فراخوانی P/Invoke در powrprof.dll) | `SetSuspendState(hibernate: true)` |
| Linux | `systemctl suspend` (جایگزین: `loginctl`) | `systemctl hibernate` (نیازمند وضعیت `disk` در `/sys/power/state`) |
| macOS | `pmset sleepnow` | پشتیبانی نمی‌شود |

## پارامترها

- **ComputerName** - رایانه‌های مقصد؛ پیش‌فرض آن رایانهٔ محلی است. ورودی
  خط لوله را می‌پذیرد. رایانه‌های راه دور به PowerShell remoting نیاز
  دارند (WinRM یا SSH)؛ ماژول نیازی نیست روی رایانهٔ راه دور نصب شود.
- **Hibernate** - به‌جای خواب (S3 / Modern Standby)، خواب زمستانی (S4).
- **Force** - پیام تأیید را رد می‌کند و یک تعلیق اجباری (بحرانی) درخواست
  می‌کند.
- **After** - تعلیق را پس از گذشت تعداد ثانیهٔ مشخص‌شده روی رایانهٔ مقصد
  انجام می‌دهد (شمارش معکوس با رسیدن فرمان آغاز می‌شود). مقدار پیش‌فرض
  (0) بی‌درنگ تعلیق می‌کند. تا زمانی که شمارش معکوس اجرا می‌شود، برای لغو
  تعلیقِ در انتظار Ctrl+C را فشار دهید.

## مثال‌ها

```powershell
Suspend-Computer -WhatIf
```

نشان می‌دهد بدون تعلیق هیچ چیزی چه اتفاقی می‌افتد.

```powershell
Suspend-Computer
```

تأیید می‌خواهد و سپس رایانهٔ محلی را به خواب می‌برد.

```powershell
Suspend-Computer -Hibernate -Force
```

رایانهٔ محلی را بی‌درنگ و بدون پیام تأیید به خواب زمستانی می‌برد.

```powershell
Suspend-Computer -After 60
```

رایانهٔ محلی را پس از 60 ثانیه به حالت تعلیق می‌برد و یک دقیقه فرصت می‌دهد
کار خود را ذخیره کنید. برای لغو، در طول شمارش معکوس Ctrl+C را فشار دهید.

```powershell
Suspend-Computer -ComputerName MEDIA-01 -After 300 -Confirm:$false
```

رایانهٔ راه دور MEDIA-01 را پنج دقیقه پس از رسیدن فرمان به حالت تعلیق
می‌برد.

```powershell
'WORKSTATION-07', 'WORKSTATION-12' | Suspend-Computer -Confirm:$false
```

دو رایانهٔ راه دور را از طریق PowerShell remoting و بدون پیام تأیید به
حالت تعلیق می‌برد.

## نکات

پیاده‌سازی Windows مستقیماً API مستندشدهٔ
[`SetSuspendState`](https://learn.microsoft.com/en-us/windows/win32/api/powrprof/nf-powrprof-setsuspendstate)
را فرا می‌خواند و هم از ترفند مستندنشدهٔ
`rundll32.exe powrprof.dll,SetSuspendState` و هم از بارگذاری WinForms
پرهیز می‌کند.
