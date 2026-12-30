/// Which release source [UpdateService] checks against.
///
/// `stable` is GitHub's public `scrunchee` Releases API; `beta` is Forgejo
/// Releases on the private `scrunchee-dev` repo (via `releases/latest`,
/// which excludes prereleases/drafts), authenticated with a user-supplied
/// read-only PAT; `prerelease` reuses the exact same Forgejo URL/token but
/// queries the full release list instead, so real, quicker iteration builds
/// (tagged as prereleases so they don't disturb Beta's "latest") are still
/// reachable through the normal update-check flow — useful on devices where
/// manually sideloading an APK is impractical (e.g. Android TV). See
/// `RELEASE.md`'s "In-app auto-update" section for the rationale behind the
/// channel split.
enum UpdateChannel { stable, beta, prerelease }
