// Configures the DocFX modern template for the versioned Bsn.* docs site.
//
// The version list itself is generated at deploy time as versions.json at
// the site root (see tools/Build-AllDocs.ps1): one entry per release tag
// plus main, with the latest release served from the site root. The
// built-in version selector (DocFX 2.82+) renders it in the navbar,
// detects the current version by longest URL prefix, and opens the same
// page in the selected version when it exists.
export default {
  versions: '/Lmt.Commons/versions.json',
}
