---
_lang: fa-IR
---
# Export-BsnAuditLog

گزارش حسابرسی یک ضبط asciicast را تبدیل می‌کند (رکوردهای
[ConvertTo-BsnAuditRecord](ConvertTo-BsnAuditRecord.md)) و به یک مقصد از
جنس SIEM می‌فرستد (issue
[#21](https://github.com/BSVN/Lmt.Commons/issues/21)): NDJSON محلی، syslog
(RFC 5424)، Splunk HEC یا رونوشت قابل‌خواندنِ حسابرسی.

## نحوهٔ استفاده

```powershell
Export-BsnAuditLog -Path session01.cast -Target NDJSON   -OutPath session01.ndjson
Export-BsnAuditLog -Path session01.cast -Target Syslog   -Server log.example
Export-BsnAuditLog -Path session01.cast -Target SplunkHec -Uri https://splunk.example:8088 -Index audit -Sourcetype 'bsn:audit:session'
Export-BsnAuditLog -Path session01.cast -Target Transcript -OutPath audit01.txt
```

از `-WhatIf`/`-Confirm` پشتیبانی می‌کند (یک برون‌بری حسابرسی که رخدادها را
بی‌صدا از دست می‌دهد بدتر از نمونه‌ای است که شکستش را اعلام می‌کند؛ شکست فرستنده‌ها
خطای خاتمه‌دهنده است).

## مقصدها

### NDJSON

یک رکورد canonical JSON در هر خط، UTF-8 بدون BOM، با پایان خط LF - مقصد
مقصد محلی‌ای که هر SIEM آن را دریافت می‌کند.

### Syslog (RFC 5424)

```
<134>1 2026-11-08T14:23:01.123456Z ws01 bsn.host bsn-1a2b3c4d5e6f BSN_SESSION_INPUT [bsn@32473 session_id="bsn-..." cast_sha256="9f86d0..." offset_ms="8123"] {"schema":"bsn.audit/1",...}
```

- PRI برابر است با facility * 8 + severity (نگاشت شدت: باز و بسته شدن +
  نشانگرها = notice، ورودی/خروجی = info، تغییر اندازه = debug)؛ facility
  به‌طور پیش‌فرض `Local0` (16) است و در بازهٔ `Local0` تا `Local7` قابل
  تنظیم است.
- APP-NAME برابر `bsn.host`، PROCID برابر شناسهٔ نشست و MSGID برابر
  `BSN_<EVENTTYPE>` است.
- دادهٔ ساختاریافته کلیدهای همبستگی را حمل می‌کند؛ SD-ID با نام `bsn@32473`
  یک **جای‌نگهدار** است - یک IANA Private Enterprise Number رایگان ثبت کنید و
  مقدار خودتان را با `-StructuredDataId` بدهید.
- MSG برابر JSON هنجاریِ فشرده است؛ بایت‌های کنترلی با JSON escape می‌شوند.
- انتقال‌ها: **UDP پیش‌فرض است** - یک دیتاگرام برای هر رکورد، به درگاه 514.
  `-Transport TCP` همان خطوط را روی TCP ساده می‌فرستد و `-Transport TLS` روی
  یک جریان رمزشده؛ قاب‌های TCP/TLS از قاب‌بندی با شمارش هشتتیِ RFC 6587
  استفاده می‌کنند. UDP و TCP ساده متن ساده را بدون تأیید تحویل می‌فرستند -
  جمع‌آورنده‌های محیط عملیاتی را به TLS بگیرید.
- `-Port` درگاه را بازنویسی می‌کند؛ وقتی داده نشود، از انتقال پیروی
  می‌کند: 514 برای UDP و TCP، و 6514 برای TLS.

### Splunk HEC

```json
{"time":1762609381.123,"host":"ws01","event":{...},"source":"bsn.host",
 "sourcetype":"bsn:audit","index":"audit",
 "fields":{"session_id":"bsn-...","event_type":"session_input",
           "severity":"info","cast_sha256":"9f86d0..."}}
```

- دسته‌ای (`-BatchSize`، پیش‌فرض 50 رخداد در هر درخواست) به
  `/services/collector/event`؛ **فقط HTTPS** - توکن هرگز روی HTTP ساده
  منتقل نمی‌شود و هرگز در لاگ ثبت نمی‌شود.
- توکن از `-Token` یا متغیر محیطی `BSN_SPLUNK_HEC_TOKEN` می‌آید؛ وقتی هیچ‌کدام
  تنظیم نباشد برون‌بری شکست می‌خورد.
- `-Ack` تحویلِ رخدادِ نمایه‌شده را از طریق نقطهٔ پایانیِ تأییدِ HEC بررسی
  می‌کند (نیازمند فعال بودن ack در سمت Splunk).
- sourcetypeهای نقطه‌دار با حروف کوچک (مانند `bsn:audit:session`) بهترین
  روش پیشنهادی Splunk است؛  `fields` فیلدهای نمایه‌شدهٔ با کاردینالیتی بالا را حمل
  می‌کند.

### Transcript

رندر قابل‌خواندن به سبک Start-Transcript با قاب حسابرسی Bsn (با معنای
`ConvertTo-BsnTranscript -HeaderMode Bsn`) - خروجی قابل‌خواندنی که حسابرسان
مستقیماً باز می‌کنند.

## زنجیرهٔ مدرک

```powershell
Export-BsnAuditLog -Path session01.cast -Target Transcript -OutPath audit01.txt
Export-BsnAuditLog -Path session01.cast -Target NDJSON -OutPath audit01.ndjson -TranscriptPath audit01.txt
```

با `-TranscriptPath`، بلوک مدرکِ هر رکورد `transcript_sha256` را در کنار
`cast_sha256` حمل می‌کند: از این رو یک یافتهٔ SIEM به رکورد ماشین‌خوان، به
cast بی‌نقص (قابل‌پخش با `Show-InteractiveTranscript`) و به فایل txt
قابل‌خواندن برای انسان پیوند داده می‌شود.

## حریم خصوصی

- رکوردهای ورودی اختیاری‌اند (`-IncludeInput`) - ورودی شامل هر چیزی است که
  تایپ شده، از جمله اطلاعات محرمانه.
- قاعدهٔ سرانگشتی ماسک‌کردن به‌طور پیش‌فرض روشن است (به سبک `password=***`)؛
  `-NoMaskSecrets` آن را خاموش می‌کند. **هرگز تضمین نیست** - اطلاعات
  محرمانه‌ای که در اعلان‌های پنهان تایپ می‌شوند قابل تشخیص نیستند.
- رکوردهای خروجی اختیاری‌اند (`-IncludeOutput`)، بدون ANSI و با محدودیت
  اندازه (`-OutputSizeCap`، پیش‌فرض 512).
- محتوای کامل و بی‌نقص در cast می‌ماند (مدرک)؛ گزارش فقط عصاره‌های محدود و
  پاک‌سازی‌شده را حمل می‌کند.

## همچنین ببینید

- [ConvertTo-BsnAuditRecord](ConvertTo-BsnAuditRecord.md) - مبدل خالص رکورد
- [ConvertTo-BsnTranscript](ConvertTo-BsnTranscript.md) - رندرِ مقصد رونوشت
- [Start-InteractiveTranscript](Start-InteractiveTranscript.md)
