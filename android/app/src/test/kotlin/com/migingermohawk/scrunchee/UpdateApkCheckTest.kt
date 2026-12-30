package com.migingermohawk.scrunchee

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UpdateApkCheckTest {
  private val app = "com.example.app"
  private val key = setOf("aa")
  private val size = 80_000_000L
  private val allowed = UpdateApkCheck.Verdict()

  private fun refused(reason: String) = UpdateApkCheck.Verdict(refusal = reason)

  @Test
  fun sameAppSameKeyIsAllowed() {
    assertEquals(allowed, UpdateApkCheck.verdict(size, app, app, key, key))
  }

  @Test
  fun aRotatedKeyThatSharesAHistoryCertificateIsAllowed() {
    assertEquals(allowed, UpdateApkCheck.verdict(size, app, app, setOf("aa", "bb"), setOf("aa")))
  }

  @Test
  fun anotherKeyIsRefused() {
    assertEquals(refused("other_key"), UpdateApkCheck.verdict(size, app, app, setOf("cc"), key))
  }

  @Test
  fun anotherPackageIsRefused() {
    assertEquals(refused("other_app"), UpdateApkCheck.verdict(size, "com.example.lookalike", app, key, key))
  }

  @Test
  fun aFileThatIsNoApkIsRefused() {
    assertEquals(refused("not_apk"), UpdateApkCheck.verdict(size, null, app, emptySet(), key))
  }

  @Test
  fun aTinyFileIsRefused() {
    assertEquals(refused("too_small"), UpdateApkCheck.verdict(5_000L, app, app, key, key))
  }

  @Test
  fun unreadableArchiveSignersWithTheSamePackageAreAllowedWithAWarning() {
    val verdict = UpdateApkCheck.verdict(size, app, app, emptySet(), key)
    assertNull(verdict.refusal)
    assertEquals(UpdateApkCheck.UNREADABLE_SIGNATURE_WARNING, verdict.warning)
  }

  @Test
  fun unreadableInstalledSignersWithTheSamePackageAreAllowedWithAWarning() {
    val verdict = UpdateApkCheck.verdict(size, app, app, key, emptySet())
    assertNull(verdict.refusal)
    assertEquals(UpdateApkCheck.UNREADABLE_SIGNATURE_WARNING, verdict.warning)
  }

  @Test
  fun unreadableSignersWithAnotherPackageAreRefused() {
    assertEquals(refused("other_app"), UpdateApkCheck.verdict(size, "com.example.lookalike", app, emptySet(), key))
  }
}
