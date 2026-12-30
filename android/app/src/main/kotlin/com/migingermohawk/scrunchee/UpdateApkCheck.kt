package com.migingermohawk.scrunchee

/**
 * SEC-01 (BACKLOG-AB14): the in-app updater only opens the installer on a
 * downloaded APK that is this app. Android's own same-key rule only guards an
 * update of the same package: a look-alike with another package id would
 * install as a second app after one "Install" tap.
 *
 * The decision is kept free of Android types so it can be unit-tested;
 * [MainActivity] reads the package name and signer digests.
 */
object UpdateApkCheck {
  /** Real update APKs are tens of MB; anything this small is a broken or wrong download. */
  const val MIN_SIZE_BYTES = 1_000_000L

  const val UNREADABLE_SIGNATURE_WARNING = "signature unreadable; Android's installer enforces the key"

  /**
   * [refusal] is why the APK must not be installed (`too_small`, `not_apk`,
   * `other_app` or `other_key`), null when it may be. [warning] is set when
   * it may be installed but its signers couldn't be compared.
   */
  data class Verdict(val refusal: String? = null, val warning: String? = null)

  /**
   * Signers are SHA-256 digests of the signing certificates, with rotation
   * history; any shared certificate counts as the same key, as Android's own
   * check does. When either set couldn't be read (some Android 9/10 builds
   * give no signing info for an APK file), the package alone decides:
   * Android's installer refuses another key for the same package anyway, and
   * refusing here would leave a TV with no in-app way to update.
   */
  fun verdict(
    fileSize: Long,
    archivePackage: String?,
    installedPackage: String,
    archiveSigners: Set<String>,
    installedSigners: Set<String>,
  ): Verdict {
    if (fileSize < MIN_SIZE_BYTES) return Verdict(refusal = "too_small")
    if (archivePackage == null) return Verdict(refusal = "not_apk")
    if (archivePackage != installedPackage) return Verdict(refusal = "other_app")
    if (archiveSigners.isEmpty() || installedSigners.isEmpty()) return Verdict(warning = UNREADABLE_SIGNATURE_WARNING)
    if (archiveSigners.intersect(installedSigners).isEmpty()) return Verdict(refusal = "other_key")
    return Verdict()
  }
}
