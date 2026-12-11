package com.billybeom.autoalphaquant.operator.ops

import android.app.Activity
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 🆕 D9f2b2b(R349 · 01 §8 미결 374 ⓒ) — X1 새 폰 받기 스캔 칸의 플랫폼 몫. 결과 = `status`(`OK` · `CANCELED` · `UNAVAILABLE` 세 값뿐) +
 * `OK` 일 때만 `text`(QR 에서 읽은 글자 그대로).
 *
 * 🔴 Google 코드 스캐너(`play-services-code-scanner`) — 카메라 화면 = Google Play 서비스 몫 → 이 앱 카메라 권한 0 · Flutter 플러그인 0.
 * 🔴 QR 만 · 글자가 아닌 QR(rawValue 없음) = `OK` + 빈 글자(티켓 읽기 거부 = 엔진 글자).
 * 🔴 화면 없음 · 스캐너 모듈 없음(처음 = 내려받는 중) · 오류 = `UNAVAILABLE` · 사용자가 닫음 = `CANCELED`.
 * 🔴 읽은 글자 = 결과로 한 번 넘기고 끝(로그 · 저장 0) · 여기서 문장을 짓지 않는다.
 */
internal object QrScanner {
    const val OK = "OK"
    const val CANCELED = "CANCELED"
    const val UNAVAILABLE = "UNAVAILABLE"

    fun scan(a: Activity?, done: (Map<String, Any?>) -> Unit) {
        if (a == null) {
            done(mapOf("status" to UNAVAILABLE))
            return
        }
        val once = AtomicBoolean(false)
        fun finish(m: Map<String, Any?>) {
            if (once.compareAndSet(false, true)) done(m)
        }
        try {
            val options = GmsBarcodeScannerOptions.Builder()
                .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
                .build()
            GmsBarcodeScanning.getClient(a, options)
                .startScan()
                .addOnSuccessListener { b -> finish(mapOf("status" to OK, "text" to (b.rawValue ?: ""))) }
                .addOnCanceledListener { finish(mapOf("status" to CANCELED)) }
                .addOnFailureListener { finish(mapOf("status" to UNAVAILABLE)) }
        } catch (e: RuntimeException) {
            finish(mapOf("status" to UNAVAILABLE))
        }
    }
}
