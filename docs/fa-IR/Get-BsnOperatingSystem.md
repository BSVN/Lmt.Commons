---
_lang: fa-IR
---
# Get-BsnOperatingSystem

سیستم‌عاملی را که PowerShell روی آن اجرا می‌شود تشخیص می‌دهد.

`Get-BsnOperatingSystem` تابع کمکی مشترکِ تشخیص سیستم‌عامل در خانوادهٔ
ماژول‌های `Bsn.*` است (ماژول `Bsn.Common`). این تابع enum بومی
`BsnOperatingSystem` را برمی‌گرداند تا cmdletها بتوانند بدون تکرار منطق
تشخیص، بر اساس پلتفرم تصمیم بگیرند. `Bsn.Host` و `Bsn.SystemManagement` از
آن برای انتخاب موتور خود استفاده می‌کنند: ConPTY در برابر `script(1)` برای
ضبط، و `SetSuspendState` در برابر `systemctl` و `pmset` برای تعلیق.

## نحو

```powershell
Get-BsnOperatingSystem
```

## خروجی‌ها

`BsnOperatingSystem` - یکی از این مقادیر:

| مقدار | نحوهٔ تشخیص |
|---|---|
| `Windows` | `RuntimeInformation.IsOSPlatform(OSPlatform.Windows)` |
| `Linux` | `RuntimeInformation.IsOSPlatform(OSPlatform.Linux)` |
| `macOS` | `RuntimeInformation.IsOSPlatform(OSPlatform.OSX)` |
| `Unknown` | هیچ‌کدام مطابقت نیافت، یا تشخیص روی میزبانِ غیر از Windows در دسترس نیست |

## مثال‌ها

```powershell
Get-BsnOperatingSystem
```

این فرمان روی یک رایانهٔ Windows مقدار `Windows`، روی Linux مقدار `Linux`
و روی macOS مقدار `macOS` را برمی‌گرداند.

```powershell
switch (Get-BsnOperatingSystem) {
    'Windows' { '.\setup-windows.ps1' }
    'Linux'   { './setup-linux.sh' }
    'macOS'   { './setup-macos.sh' }
    default   { throw 'Unsupported platform.' }
}
```

یک اسکریپت نصب را بر اساس پلتفرم تشخیص‌داده‌شده شاخه‌بندی می‌کند.

## نکات

- تشخیص از API بومی دات‌نت استفاده می‌کند، یعنی
  `System.Runtime.InteropServices.RuntimeInformation.IsOSPlatform` (که در
  دات‌نت Core، دات‌نت 5 به بعد و دات‌نت Framework 4.7.1 به بعد وجود دارد و
  Windows 10 نسخهٔ 1809 به بعد آن را به همراه دارد)، و در میزبان‌های
  قدیمی‌تر Windows PowerShell، جایی که این API نیست، به متغیر `$env:OS`
  بازمی‌گردد.
- آن را به خواندن مستقیم `$PSVersionTable.Platform` ترجیح بدهید: این کلید
  در Windows PowerShell 5.1 وجود ندارد و دسترسی به آن زیر
  `Set-StrictMode -Version Latest` خطای `PropertyNotFoundException` پرتاب
  می‌کند.

## همچنین ببینید

- [about_Bsn.Common](about_Bsn.Common.md)
- [Suspend-Computer](Suspend-Computer.md)
- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
