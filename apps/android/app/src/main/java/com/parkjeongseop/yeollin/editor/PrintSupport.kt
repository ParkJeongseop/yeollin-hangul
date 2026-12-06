package com.parkjeongseop.yeollin.editor

import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * WebView 인쇄 어댑터를 감싸 출력이 끝난 시점(onFinish)을 알려 준다.
 * 웹의 인쇄용 DOM 은 이 시점까지 유지되어야 하므로 그 뒤에 브리지 응답을 보낸다.
 */
class FinishAwarePrintAdapter(
    private val delegate: PrintDocumentAdapter,
    private val onFinished: () -> Unit,
) : PrintDocumentAdapter() {
    override fun onStart() = delegate.onStart()

    override fun onLayout(
        oldAttributes: PrintAttributes?,
        newAttributes: PrintAttributes?,
        cancellationSignal: CancellationSignal?,
        callback: LayoutResultCallback?,
        extras: Bundle?,
    ) = delegate.onLayout(oldAttributes, newAttributes, cancellationSignal, callback, extras)

    override fun onWrite(
        pages: Array<out PageRange>?,
        destination: ParcelFileDescriptor?,
        cancellationSignal: CancellationSignal?,
        callback: WriteResultCallback?,
    ) = delegate.onWrite(pages, destination, cancellationSignal, callback)

    override fun onFinish() {
        delegate.onFinish()
        onFinished()
    }
}

object PrintMedia {
    /** 문서 첫 쪽 크기에 맞는 용지. A4 는 표준 용지로, 그 밖은 사용자 정의 용지로 요청한다. */
    fun mediaSize(widthMm: Double, heightMm: Double): PrintAttributes.MediaSize {
        val isA4Portrait = abs(widthMm - 210) < 2 && abs(heightMm - 297) < 2
        val isA4Landscape = abs(widthMm - 297) < 2 && abs(heightMm - 210) < 2
        return when {
            isA4Portrait -> PrintAttributes.MediaSize.ISO_A4
            isA4Landscape -> PrintAttributes.MediaSize.ISO_A4.asLandscape()
            else -> PrintAttributes.MediaSize(
                "yeollin_${widthMm.roundToInt()}x${heightMm.roundToInt()}",
                // 인쇄 화면의 용지 이름. 언어와 무관하게 크기만 적는다.
                "${widthMm.roundToInt()}×${heightMm.roundToInt()} mm",
                mils(widthMm),
                mils(heightMm),
            )
        }
    }

    fun mils(mm: Double): Int = (mm / 25.4 * 1000).roundToInt()
}
