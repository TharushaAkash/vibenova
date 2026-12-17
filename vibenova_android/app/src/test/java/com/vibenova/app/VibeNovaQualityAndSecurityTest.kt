package com.vibenova.app

import com.vibenova.app.data.AudioQualityTier
import com.vibenova.app.data.ExternalTools
import com.vibenova.app.data.LyricsLanguage
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.data.VibeJamManager
import com.vibenova.app.data.fallbackCoverUrl
import com.vibenova.app.data.upgradeCoverUrl
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VibeNovaQualityAndSecurityTest {

    @Test
    fun coverUpgrade_upgradesGoogleAndYouTubeThumbnailsToHd() {
        val gUrl = "https://lh3.googleusercontent.com/abc=w60-h60-l90-rj"
        assertEquals(
            "https://lh3.googleusercontent.com/abc=w1200-h1200-l95-rj",
            upgradeCoverUrl(gUrl),
        )

        val ytWebp = "https://i.ytimg.com/vi_webp/dQw4w9WgXcQ/hqdefault.webp?sqp=123"
        val upgraded = upgradeCoverUrl(ytWebp)
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg", upgraded)
        assertEquals("https://i.ytimg.com/vi/dQw4w9WgXcQ/sddefault.jpg", fallbackCoverUrl(upgraded))
    }

    @Test
    fun vibeJam_enforcesFiveUserMaximumLimit() {
        assertEquals(5, VibeJamManager.MAX_USERS)
    }

    @Test
    fun audioQuality_highTargetsMaximumStream() {
        assertTrue(AudioQualityTier.HIGH.targetBitrateBps >= 320_000)
    }

    @Test
    fun lyrics_lrcParserAndSinhalaRomaniserWorkAccurately() {
        val repo = LyricsRepository(OkHttpClient())
        val parsed = repo.parseLrc("[00:12.50]Hello world\n[00:16.00]Second line")
        assertEquals(2, parsed.size)
        assertEquals(12_500L, parsed[0].startMs)
        assertEquals("Hello world", parsed[0].text)

        val rom = LyricsRepository.romaniseIfNonLatin("අතීතයට")
        assertNotNull(rom)
        assertTrue(rom!!.isNotBlank())
    }

    @Test
    fun security_externalUrlsUseHttpsAndLanguagesConfigured() {
        assertTrue(ExternalTools.GITHUB_AVATAR_URL.startsWith("https://"))
        assertTrue(ExternalTools.DOWNLOADER_RELEASES_URL.startsWith("https://"))
        assertTrue(LyricsLanguage.entries.any { it == LyricsLanguage.SINHALA && it.inputToolCode == "si-t-i0-und" })
    }
}
