package com.vibenova.app.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object VibeColors {
    val Background = Color(0xFF000000)
    val Surface = Color(0xFF141416)
    val SurfaceElevated = Color(0xFF1E1E24)
    val GlassFill = Color(0x22FFFFFF)
    val GlassBorder = Color(0x2EFFFFFF)
    val TextPrimary = Color(0xFFFFFFFF)
    val TextSecondary = Color(0xFFA1A1AA)
    val TextMuted = Color(0xFF71717A)
    val AccentCoral = Color(0xFFFF6B4A)
}

@Composable
fun VibeNovaTheme(
    accent: Color = VibeColors.AccentCoral,
    content: @Composable () -> Unit,
) {
    val scheme = darkColorScheme(
        primary = accent,
        onPrimary = Color.Black,
        secondary = accent,
        onSecondary = Color.Black,
        background = VibeColors.Background,
        onBackground = VibeColors.TextPrimary,
        surface = VibeColors.Surface,
        onSurface = VibeColors.TextPrimary,
        outline = VibeColors.GlassBorder,
    )
    MaterialTheme(
        colorScheme = scheme,
        content = content,
    )
}
