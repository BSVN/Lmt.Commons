---
_lang: fa-IR
---
# ConvertTo-BsnAuditRecord

یک ضبط asciicast (`.cast`) را به رکوردهای حسابرسیِ هنجاری تبدیل می‌کند -
نمایهٔ ماشین‌خوانِ مدرک ضبط‌شده (issue
[#21](https://github.com/BSVN/Lmt.Commons/issues/21)).

یک ضبط، چند مصرف‌کننده - لایه‌بندیِ عمدی، بدون تجزیه‌گرهای موازی:

| خروجی | مصرف‌کننده |
|---|---|
| فایل `.cast` | مدرک بی‌نقص تا سطح بیت، قابل‌پخش |
| پخش‌کنندهٔ `Show-InteractiveTranscript` | انسان‌ها، پخش تعاملی |
| `.txt` به سبک Start-Transcript (`ConvertTo-BsnTranscript`) | انسان‌ها / حسابرسان |
| رکوردهای هنجاری حسابرسی (**این cmdlet**) | ماشین‌ها / SIEM - نمایه و هشدار |

اصل طراحی: **گزارش نمایه است و cast مدرک.** هر رکورد `cast_sha256` +
`event_index` + `offset_ms` را حمل می‌کند، تا هر یافتهٔ SIEM را بتوان بی‌نقص
و تا سطح بیت از cast دوباره پخش کرد.

## نحوهٔ استفاده

```powershell
ConvertTo-BsnAuditRecord session01.cast                              # باز و بسته شدن نشست، تغییر اندازه، نشانگر، خلاصه
ConvertTo-BsnAuditRecord session01.cast -IncludeInput                # + رکوردهای ورودیِ ماسک‌شده
ConvertTo-BsnAuditRecord session01.cast -IncludeOutput               # + رکوردهای خروجیِ بدون ANSI و محدودشده
ConvertTo-BsnAuditRecord session01.cast | ConvertTo-Json             # مناسب خط لوله
```

این تبدیل خالص است: از تجزیه‌گر مشترک `Get-BsnCastTimeline` استفاده
می‌کند (بدون پخش در کنسول و بدون شبکه) و رکوردهای `PSCustomObject` قابل
تبدیل به JSON با ترتیب پایدار خاصیت‌ها منتشر می‌کند.

## رکورد هنجاری (اسکیمای `bsn.audit/1`)

```json
{
  "schema": "bsn.audit/1",
  "time": "2026-11-08T14:23:01.123456Z",
  "event": { "kind": "session_activity", "type": "session_input", "outcome": "success" },
  "severity": "info",
  "session": { "id": "bsn-1a2b3c4d5e6f", "recorded_by": "bsn.host 0.3.0",
                "host": "ws01", "user": "jdoe", "runas_user": "CONTOSO\\admin",
                "shell": "pwsh", "command": "pwsh -NoProfile", "origin": "local" },
  "position": { "offset_ms": 8123, "event_index": 412, "stream": "input" },
  "input": { "text": "ls -la\r", "masked": true },
  "evidence": { "cast_path": "audit/session01.cast", "cast_sha256": "9f86d0...",
                "cast_bytes": 1048576, "transcript_sha256": null }
}
```

- **time** - زمان UTC در قالب RFC 3339 با کسری از ثانیه: مهر زمانی سرآیند
  cast به‌علاوهٔ فاصلهٔ نسبی رخداد (فایل‌های cast فقط زمان‌های نسبی را نگه
  می‌دارند).
- **severity** - notice (برای `session_open`/`session_close`/
  `session_marker`/`session_summary`)، info (ورودی/خروجی)، debug (تغییر
  اندازه)؛ برون‌بری‌کنندهٔ syslog آن را به مقدارهای PRI در RFC 5424 نگاشت
  می‌کند.
- **session** - `shell` و `command` از سرآیند cast می‌آیند؛ `host` و `user`
  برای فایل‌های cast ساخته‌شده در اکوسیستم خالی‌اند مگر اینکه با
  `-ComputerName`/`-UserName` داده شوند، و `runas_user` تنها وقتی پر است که
  ضبط، هویت اجرا را حمل کند - ضبط‌هایی که
  `Start-InteractiveTranscript` ساخته است آن‌ها را در بلوک فرادادهٔ `bsn`
  سرآیند حمل می‌کنند، که زمینهٔ نشست را به‌طور خودکار پر می‌کند (همراه با
  `id` از GUID شناسهٔ نشستِ ضبط‌شده و `recorded_by` از نسخهٔ ماژول
  ضبط‌کننده). پارامترهای صریح همچنان بر بلوک اولویت دارند.
- **input** - اختیاری (`-IncludeInput`)؛ به‌طور پیش‌فرض با قاعدهٔ سرانگشتی
  ماسک می‌شود (`password=***`)، و `-NoMaskSecrets` آن را خاموش می‌کند. این
  قاعده هرگز تضمین نیست - اطلاعات محرمانه‌ای که در اعلان‌های پنهان تایپ
  می‌شوند قابل تشخیص نیستند.
- **output** - اختیاری (`-IncludeOutput`)؛ بدون ANSI، با حلِ بازنویسی
  carriage return، محدود به `-OutputSizeCap` (پیش‌فرض 512) و در صورت بریده
  شدن، نشانه‌گذاری‌شده.
- **evidence** - وقتی `-TranscriptPath` به رندر قابل‌خواندنِ همان cast
  اشاره کند، `transcript_sha256` در رکورد جای می‌گیرد و یافتهٔ SIEM را به
  رکورد ماشین‌خوان، به پخش بی‌نقص و به فایل txt قابل‌خواندن برای انسان
  پیوند می‌دهد.

## طبقه‌بندی رخدادها

| `event.type` | منبع در cast | شدت |
|---|---|---|
| `session_open` | سرآیند | notice |
| `session_input` | رخدادهای `i` (`-IncludeInput`) | info |
| `session_output` | رخدادهای `o` (`-IncludeOutput`) | info |
| `session_resize` | رخدادهای `r` | debug |
| `session_marker` | رخدادهای `m` | notice |
| `session_close` | پایان خط زمانی | notice |
| `session_summary` | شمارش‌های برگرفته - همیشه منتشر می‌شود | notice |

## همچنین ببینید

- [Export-BsnAuditLog](Export-BsnAuditLog.md) - مقصدهای NDJSON / syslog
  (RFC 5424) / Splunk HEC / رونوشت
- [ConvertTo-BsnTranscript](ConvertTo-BsnTranscript.md) - رندر قابل‌خواندن
  همان مدرک
- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
