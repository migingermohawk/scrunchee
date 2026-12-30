import java.io.FileInputStream
import java.security.MessageDigest
import java.util.Properties
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
  id("com.android.application")
  id("kotlin-android")
  // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
  id("dev.flutter.flutter-gradle-plugin")
}

val mpvVersion = "v1.0.7"
val mpvDir = layout.buildDirectory.dir("libmpv").get().asFile
val mpvAar = "libmpv-release.aar"
// SHA-256 of the exact release file (BACKLOG-AA75); update it with mpvVersion.
val mpvSha256 = "d55d440e587b2a9ffb91874d93069460a987be05fe72af8394849983f0df2d7a"

val downloadLibmpv by tasks.registering {
  val stamp = File(mpvDir, ".version")
  outputs.upToDateWhen { stamp.exists() && stamp.readText().trim() == mpvVersion }
  doLast {
    mpvDir.mkdirs()
    val url = "https://github.com/edde746/libmpv-android/releases/download/$mpvVersion/$mpvAar"
    val aar = File(mpvDir, mpvAar)
    providers.exec { commandLine("curl", "-sfL", url, "-o", aar.absolutePath) }.result.get()
    val actual = MessageDigest.getInstance("SHA-256").digest(aar.readBytes()).joinToString("") { "%02x".format(it) }
    if (actual != mpvSha256) {
      aar.delete()
      throw GradleException("libmpv AAR $mpvVersion checksum mismatch: expected $mpvSha256 but got $actual")
    }
    stamp.writeText(mpvVersion)
  }
}

// Extract libc++_shared.so from the libmpv AAR so the app source set can package
// it with top merge priority (see packaging { jniLibs } and sourceSets below).
val extractMpvLibcxx by tasks.registering {
  dependsOn(downloadLibmpv)
  val aar = File(mpvDir, mpvAar)
  val outDir = File(mpvDir, "libcxx")
  inputs.file(aar)
  outputs.dir(outDir)
  doLast {
    outDir.deleteRecursively() // drop stale ABIs from a previous AAR version
    outDir.mkdirs()
    providers.exec {
      commandLine(
        "unzip",
        "-q",
        "-o",
        aar.absolutePath,
        "jni/*/libc++_shared.so",
        "-d",
        outDir.absolutePath
      )
    }.result.get()
  }
}

// libdovi is built from quietvoid/dovi_tool's `dolby_vision` crate (MIT) instead of
// downloading someone's prebuilt copy. Needs Rust (rustup) with the four Android targets:
//   rustup target add aarch64-linux-android armv7-linux-androideabi i686-linux-android x86_64-linux-android
val doviVersion = "2.3.1"
val doviSha256 = "090888c35da017e290614b70108653ea975034c23b48ddd459538a1a6e4cc05a"
val doviDir = layout.buildDirectory.dir("libdovi").get().asFile
val doviAbis = mapOf(
  "arm64-v8a" to "aarch64-linux-android",
  "armeabi-v7a" to "armv7-linux-androideabi",
  "x86" to "i686-linux-android",
  "x86_64" to "x86_64-linux-android"
)

val buildLibdovi by tasks.registering {
  val stamp = File(doviDir, ".version")
  val stampText = "$doviVersion-from-source-4abi"
  outputs.upToDateWhen { stamp.exists() && stamp.readText().trim() == stampText }
  doLast {
    doviDir.deleteRecursively()
    doviDir.mkdirs()
    val archive = File(doviDir, "dovi_tool-$doviVersion.tar.gz")
    providers.exec {
      commandLine("curl", "-sfL", "https://github.com/quietvoid/dovi_tool/archive/refs/tags/$doviVersion.tar.gz", "-o", archive.absolutePath)
    }.result.get()
    val actual = MessageDigest.getInstance("SHA-256").digest(archive.readBytes())
      .joinToString("") { "%02x".format(it) }
    check(actual == doviSha256) { "dovi_tool $doviVersion checksum mismatch: $actual" }
    val srcDir = File(doviDir, "src")
    srcDir.deleteRecursively()
    srcDir.mkdirs()
    providers.exec { commandLine("tar", "-xzf", archive.absolutePath, "-C", srcDir.absolutePath, "--strip-components=1") }.result.get()
    archive.delete()

    val cargo = listOf(
      System.getenv("CARGO"),
      "${System.getenv("CARGO_HOME") ?: System.getProperty("user.home") + "/.cargo"}/bin/cargo"
    ).firstOrNull { it != null && File(it).canExecute() } ?: "cargo"
    doviAbis.forEach { (abi, triple) ->
      providers.exec {
        workingDir = File(srcDir, "dolby_vision")
        commandLine(
          cargo, "rustc", "--locked", "--profile", "release-deploy", "--features", "capi",
          "--crate-type", "staticlib", "--target", triple, "--target-dir", File(doviDir, "target").absolutePath,
          "--", "-Cpanic=abort"
        )
      }.result.get()
      val outDir = File(doviDir, "$abi/lib")
      outDir.mkdirs()
      File(doviDir, "target/$triple/release-deploy/libdolby_vision.a").copyTo(File(outDir, "libdovi.a"), overwrite = true)
    }
    srcDir.deleteRecursively()
    File(doviDir, "target").deleteRecursively()
    stamp.writeText(stampText)
  }
}

android {
  namespace = "com.migingermohawk.scrunchee"
  compileSdk = flutter.compileSdkVersion
  ndkVersion = flutter.ndkVersion

  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_11
    targetCompatibility = JavaVersion.VERSION_11
  }

  defaultConfig {
    applicationId = "com.migingermohawk.scrunchee"
    // You can update the following values to match your application needs.
    // For more information, see: https://flutter.dev/to/review-gradle-config.
    minSdk = 25 // Fire OS 6.x (API 25); overrides libmpv-android's minSdk=26
    targetSdk = flutter.targetSdkVersion
    versionCode = flutter.versionCode
    versionName = flutter.versionName

    externalNativeBuild {
      cmake {
        arguments += listOf(
          "-DDOVI_ENABLE_LIBDOVI=ON",
          "-DDOVI_LIBDOVI_PREBUILT_ROOT=${doviDir.absolutePath}"
        )
      }
    }

    if (System.getenv("AMAZON") != null) {
      versionCode = (flutter.versionCode ?: 0) + 3000
      ndk {
        abiFilters += listOf("armeabi-v7a", "arm64-v8a")
      }
    }
  }

  externalNativeBuild {
    cmake {
      path = file("src/main/cpp/CMakeLists.txt")
    }
  }

  signingConfigs {
    create("release") {
      val keystorePropertiesFile = rootProject.file("key.properties")
      if (keystorePropertiesFile.exists()) {
        val keystoreProperties = Properties()
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))

        keyAlias = keystoreProperties["keyAlias"] as String
        keyPassword = keystoreProperties["keyPassword"] as String
        storeFile = file(keystoreProperties["storeFile"] as String)
        storePassword = keystoreProperties["storePassword"] as String
      }
    }
  }

  buildTypes {
    release {
      // Only use release signing if key.properties exists (not in CI/CD)
      val keystorePropertiesFile = rootProject.file("key.properties")
      if (keystorePropertiesFile.exists()) {
        signingConfig = signingConfigs.getByName("release")
      }
      // If key.properties doesn't exist, it will use debug signing for CI builds
      ndk {
        debugSymbolLevel = "FULL"
      }
    }
  }

  packaging {
    jniLibs {
      // pickFirst only suppresses the duplicate libc++ merge error; the
      // sourceSets rule below makes libmpv's newer runtime win for
      // std::from_chars<float>, while older native consumers remain ABI-compatible.
      pickFirsts.add("lib/*/libc++_shared.so")
    }
  }

  sourceSets {
    getByName("main") {
      // PROJECT-scope jniLibs merge ahead of subprojects/AARs, so dependency
      // order cannot accidentally select the older libc++ copy.
      jniLibs.srcDir(File(mpvDir, "libcxx/jni"))
    }
  }
}

kotlin {
  compilerOptions {
    jvmTarget.set(JvmTarget.JVM_11)
  }
}

flutter {
  source = "../.."
}

tasks.matching { it.name.contains("CMake") || it.name.contains("externalNative") }.configureEach {
  dependsOn(buildLibdovi)
}

tasks.matching { it.name.startsWith("pre") && it.name.endsWith("Build") }.configureEach {
  dependsOn(downloadLibmpv, extractMpvLibcxx)
}
// Gradle snapshots jniLibs source dirs before task execution; this keeps the
// extracted libmpv libc++ directory present during input discovery.
tasks.matching { it.name.startsWith("merge") && it.name.endsWith("JniLibFolders") }.configureEach {
  dependsOn(extractMpvLibcxx)
}

dependencies {
  implementation(files(File(mpvDir, mpvAar)))
  implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

  // Android TV Watch Next integration
  implementation("androidx.tvprovider:tvprovider:1.0.0")

  // Media3 ExoPlayer for Android
  implementation("androidx.media3:media3-exoplayer:1.9.2")
  implementation("androidx.media3:media3-exoplayer-hls:1.9.2")
  implementation("androidx.media3:media3-ui:1.9.2")
  implementation("androidx.media3:media3-common:1.9.2")

  // Cronet for HTTP/2 multiplexing + better connection management
  implementation("androidx.media3:media3-datasource-cronet:1.9.2")
  implementation("org.chromium.net:cronet-embedded:143.7445.0")

  // FFmpeg audio decoder for unsupported codecs (ALAC, DTS, TrueHD, etc.)
  implementation("org.jellyfin.media3:media3-ffmpeg-decoder:1.9.0+1")

  // Keeping libass in-project lets its static core share the app's native
  // packaging rules.
  implementation(project(":libass"))

  testImplementation("junit:junit:4.13.2")
}
