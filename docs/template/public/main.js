// Configures the DocFX modern template for the versioned, multilingual
// Bsn.* docs site. The options are listed on the export at the end.
//
// versions: the version list is generated at deploy time as versions.json
// at the site root (see tools/Build-AllDocs.ps1): one entry per release tag
// plus main, with the latest release served from the site root. The
// built-in version selector (DocFX 2.82+) renders it in the navbar,
// detects the current version by longest URL prefix, and opens the same
// page in the selected version when it exists.
//
// locales: the list of help cultures of THIS version (en-US, fa-IR, ...),
// generated as public/locales.json next to this file (see
// tools/Build-DocsSite.ps1). The built-in locale selector (same DocFX
// release) renders it next to the version selector, detects the current
// culture the same way, and opens the same page in the selected culture. A
// page without a counterpart there falls back to that culture's home page.
// A version built from a single culture has no file, so it shows no
// selector at all rather than one that leads nowhere.

// Every string the client script of the template shows, by the name of
// its loc:* meta tag, plus the strings that are already in the HTML: an
// attribute selector and the attribute it carries.
const persianChrome = {
  meta: {
    inThisArticle: 'در این مقاله',
    searchResultsCount: '{count} نتیجه برای «{query}»',
    searchNoResults: 'نتیجه‌ای برای «{query}» پیدا نشد',
    tocFilter: 'فیلتر بر اساس عنوان',
    nextArticle: 'بعدی',
    prevArticle: 'قبلی',
    pagePrev: 'قبلی',
    pageNext: 'بعدی',
    anchor: 'لنگر',
    themeLight: 'روشن',
    themeDark: 'تیره',
    themeAuto: 'خودکار',
    changeTheme: 'تغییر پوسته',
    changeVersion: 'تغییر نسخه',
    changeLocale: 'تغییر زبان',
    changeMoniker: 'تغییر مونیکر',
    copy: 'کپی',
    downloadPdf: 'دانلود PDF',
  },
  html: [
    ['#search-query', 'placeholder', 'جستجو'],
    ['button[aria-label="Toggle navigation"]', 'aria-label', 'نمایش یا پنهان کردن پیمایش'],
  ],
}

function localizePersianChrome() {
  // DocFX resolves the text of its page chrome once per site, in English.
  // The Persian pages declare their language to it (_lang: fa-IR), which
  // renders them right-to-left with lang="fa-IR" on the root element;
  // their chrome is translated here, before the template renders its
  // navigation.
  if (!document.documentElement.lang.toLowerCase().startsWith('fa')) return

  for (const [name, text] of Object.entries(persianChrome.meta)) {
    const meta = document.querySelector(`meta[name="loc:${name}"]`)
    if (meta) meta.content = text
  }
  for (const [selector, attribute, text] of persianChrome.html) {
    for (const element of document.querySelectorAll(selector)) {
      element.setAttribute(attribute, text)
    }
  }
}

export default {
  versions: '/Lmt.Commons/versions.json',
  locales: new URL('./locales.json', import.meta.url).href,
  start: localizePersianChrome,
}
