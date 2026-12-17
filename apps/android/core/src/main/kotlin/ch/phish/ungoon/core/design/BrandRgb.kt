package ch.phish.ungoon.core.design

import kotlin.math.roundToInt

/** One opaque sRGB colour, 0..1 per channel (values outside are clamped by the factories). */
data class BrandRgb(val red: Double, val green: Double, val blue: Double) {
    /** `"#143C44"`, 8 bits per channel, rounded. */
    val hexString: String
        get() = "#" + listOf(red, green, blue).joinToString("") { "%02X".format((it * 255).roundToInt()) }

    /** `0xFF143C44`, for `Color(Int)` and the like. */
    val argb: Int
        get() = listOf(red, green, blue).fold(0xFF) { value, channel -> (value shl 8) or (channel * 255).roundToInt() }

    /** This colour at [share] (0..1) laid over [ground]: the opaque result of a translucent tint. */
    fun over(ground: BrandRgb, share: Double): BrandRgb = of(
        red * share + ground.red * (1 - share),
        green * share + ground.green * (1 - share),
        blue * share + ground.blue * (1 - share),
    )

    companion object {
        fun of(red: Double, green: Double, blue: Double) =
            BrandRgb(red.coerceIn(0.0, 1.0), green.coerceIn(0.0, 1.0), blue.coerceIn(0.0, 1.0))

        /** `BrandRgb.hex(0x143C44)`. */
        fun hex(value: Int) =
            of((value shr 16 and 0xFF) / 255.0, (value shr 8 and 0xFF) / 255.0, (value and 0xFF) / 255.0)

        /** Parses `"#143C44"` or `"143C44"`, any case; null for anything else. */
        fun parse(text: String): BrandRgb? {
            val digits = text.removePrefix("#")
            if (digits.length != 6 || !digits.all { it in '0'..'9' || it in 'a'..'f' || it in 'A'..'F' }) return null
            return hex(digits.toInt(16))
        }
    }
}

/** The four appearances every app token has a value for. High contrast = Android's contrast setting. */
enum class BrandAppearance(val isDark: Boolean, val isHighContrast: Boolean) {
    Light(false, false),
    Dark(true, false),
    LightHighContrast(false, true),
    DarkHighContrast(true, true);

    companion object {
        fun of(isDark: Boolean, isHighContrast: Boolean) =
            entries.first { it.isDark == isDark && it.isHighContrast == isHighContrast }
    }
}
