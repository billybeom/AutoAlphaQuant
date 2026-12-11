import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 🆕 R288 — release 서명(설계 13 §8 R288 · 절차 = docs/SETUP.md §8).
//
// 🔴 release 는 저장소 밖 서명 파일이 있을 때만 만들어진다. debug 키로 조용히 서명하지 않는다 — 처음 설치한 서명은 바꿀 수 없다
//    (바꾸려면 앱을 지워야 하고, 그러면 폰의 원장 · Keystore 키가 사라진다).
// 🔵 자리 = %USERPROFILE%\aaq-secrets\aaq_operator_signing.properties (다른 자리 = -Paaq.signing=<파일>).
//    칸 넷 = storeFile(그 파일 옆의 이름) · storePassword · keyAlias · keyPassword. 값은 여기 · 로그 어디에도 적지 않는다.
// 🔵 서명 키 없이 release 를 확인할 때 = -Paaq.releaseCheck=true — debug 키로 서명하되 앱 id 가 …operator.relcheck 라
//    운영 앱을 덮거나 지우지 못한다.
val releaseCheck: Boolean = providers.gradleProperty("aaq.releaseCheck").orNull == "true"
val signingFile: File =
    File(
        providers.gradleProperty("aaq.signing").orNull
            ?: "${System.getProperty("user.home")}/aaq-secrets/aaq_operator_signing.properties",
    )
val signingProps: Properties =
    Properties().apply {
        if (!releaseCheck && signingFile.isFile) signingFile.inputStream().use { load(it) }
    }

fun signingValue(key: String): String = signingProps.getProperty(key)?.trim().orEmpty()

val signingStore: File = File(signingFile.absoluteFile.parentFile, signingValue("storeFile"))
val signingProblem: String? =
    when {
        releaseCheck -> null
        !signingFile.isFile -> "signing file not found: ${signingFile.path}"
        else -> {
            val blank =
                listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
                    .firstOrNull { signingValue(it).isEmpty() }
            when {
                blank != null -> "value missing in signing file: $blank"
                !signingStore.isFile -> "keystore not found next to the signing file: ${signingStore.name}"
                signingValue("keyAlias").equals("androiddebugkey", ignoreCase = true) -> "debug key must not sign a release build"
                else -> null
            }
        }
    }

// 🆕 R332(미결 273) — 판 번호(versionCode) = 이 커밋까지의 커밋 수. main 은 squash 병합이라 한 줄로만 자라서 늘기만 한다
//    → 안드로이드가 더 낮은 판 덮어 깔기를 거부한다(INSTALL_FAILED_VERSION_DOWNGRADE · 옛 엔진이 새 원장을 여는 길을 막는다).
// 🔴 release 는 이 값을 읽지 못하면 만들지 않는다(늘 1 로 돌아가면 막이가 사라진다) · 판 이름 = pubspec 판 + 커밋 앞 8자리.
fun gitLine(vararg args: String): String? =
    runCatching {
        providers
            .exec { commandLine("git", "-C", rootDir.absolutePath, *args) }
            .standardOutput.asText
            .get()
            .trim()
    }.getOrNull()

val gitCommitCount: Int? = gitLine("rev-list", "--count", "HEAD")?.toIntOrNull()?.takeIf { it > 1 }
val gitShortSha: String? = gitLine("rev-parse", "--short=8", "HEAD")?.takeIf { Regex("[0-9a-f]{8}").matches(it) }
val versionProblem: String? =
    if (gitCommitCount == null || gitShortSha == null) "version code from git commit count unavailable" else null

android {
    namespace = "com.billybeom.autoalphaquant.operator"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // 🔴 운영 폰에 깔리는 앱 id — 바꾸지 않는다(P1). 접미가 없는 것은 release 하나뿐이다.
        applicationId = "com.billybeom.autoalphaquant.operator"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = gitCommitCount ?: flutter.versionCode
        versionName = flutter.versionName + (gitShortSha?.let { "+$it" } ?: "")
        manifestPlaceholders["aaqLabel"] = "AutoAlphaQuant"
    }

    signingConfigs {
        if (!releaseCheck && signingProblem == null) {
            create("operator") {
                storeFile = signingStore
                storePassword = signingValue("storePassword")
                keyAlias = signingValue("keyAlias")
                keyPassword = signingValue("keyPassword")
            }
        }
    }

    buildTypes {
        // 🔴 debug · profile = 다른 앱 id(R288) — `flutter run` · `flutter install` · `flutter test integration_test` 는
        //    기기에 있는 같은 id 의 앱을 스스로 지운다. id 가 갈리면 운영 앱(원장 · 키)에 닿지 못한다.
        debug {
            applicationIdSuffix = ".debug"
            manifestPlaceholders["aaqLabel"] = "AAQ debug"
        }
        getByName("profile") {
            applicationIdSuffix = ".profile"
            manifestPlaceholders["aaqLabel"] = "AAQ profile"
        }
        release {
            if (releaseCheck) {
                applicationIdSuffix = ".relcheck"
                manifestPlaceholders["aaqLabel"] = "AAQ relcheck"
                signingConfig = signingConfigs.getByName("debug")
            } else {
                signingConfig = signingConfigs.findByName("operator")
            }
        }
    }
}

// 🔴 서명할 수 없으면 release 를 만들지 않는다(debug · profile · 검증 빌드는 그대로).
tasks.configureEach {
    if (name == "preReleaseBuild") {
        doFirst {
            signingProblem?.let {
                throw GradleException("AAQ_RELEASE_SIGNING: $it (see docs/SETUP.md section 8)")
            }
            versionProblem?.let {
                throw GradleException("AAQ_RELEASE_VERSION: $it (see docs/SETUP.md section 8)")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ) — X1 새 폰 받기 넘김 QR 읽기: Google 코드 스캐너(카메라 화면 = Google Play 서비스 · 이 앱
// 카메라 권한 0 · Flutter 플러그인 0 · 판 고정).
dependencies {
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
}
