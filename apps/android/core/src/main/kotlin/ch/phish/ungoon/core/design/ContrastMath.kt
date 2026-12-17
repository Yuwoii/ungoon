package ch.phish.ungoon.core.design

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/** WCAG 2 contrast and the colour helpers the token tests need. */
object ContrastMath {
    /** 0 = black, 1 = white. */
    fun relativeLuminance(color: BrandRgb): Double =
        0.2126 * linearised(color.red) + 0.7152 * linearised(color.green) + 0.0722 * linearised(color.blue)

    /** 1..21, symmetric. */
    fun ratio(first: BrandRgb, second: BrandRgb): Double {
        val a = relativeLuminance(first)
        val b = relativeLuminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /** CIE L* (0..100): perceived lightness in greyscale. */
    fun greyscaleLightness(color: BrandRgb): Double {
        val y = relativeLuminance(color)
        return if (y > 216.0 / 24389.0) 116 * y.pow(1.0 / 3.0) - 16 else y * 24389.0 / 27.0
    }

    /** HSL hue in degrees (0..<360), null for greys. */
    fun hue(color: BrandRgb): Double? {
        val high = maxOf(color.red, color.green, color.blue)
        val delta = high - minOf(color.red, color.green, color.blue)
        if (delta <= 1e-9) return null
        val sextant = when (high) {
            color.red -> ((color.green - color.blue) / delta).rem(6.0)
            color.green -> (color.blue - color.red) / delta + 2
            else -> (color.red - color.green) / delta + 4
        }
        return (sextant * 60).let { if (it < 0) it + 360 else it }
    }

    /** HSL saturation, 0..1. */
    fun saturation(color: BrandRgb): Double {
        val high = maxOf(color.red, color.green, color.blue)
        val low = minOf(color.red, color.green, color.blue)
        if (high - low <= 1e-9) return 0.0
        return (high - low) / (1 - abs(high + low - 1))
    }

    /** Red is for faults only. The band ends below the accessible orange (about 15 degrees), which is a warning. */
    fun isInRedBand(color: BrandRgb): Boolean {
        val hue = hue(color) ?: return false
        return saturation(color) >= RED_MINIMUM_SATURATION && (hue >= RED_FROM || hue <= RED_TO)
    }

    const val RED_FROM = 345.0
    const val RED_TO = 12.0
    const val RED_MINIMUM_SATURATION = 0.3

    private fun linearised(channel: Double): Double =
        if (channel <= 0.04045) channel / 12.92 else ((channel + 0.055) / 1.055).pow(2.4)
}
