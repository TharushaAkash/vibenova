package com.vibenova.app

import android.app.Application
import com.vibenova.app.data.InnerTubeClient
import com.vibenova.app.data.LocalLibraryStore
import com.vibenova.app.data.LyricsRepository
import com.vibenova.app.player.PlayerManager

class VibeNovaApp : Application() {
    lateinit var innerTube: InnerTubeClient
        private set
    lateinit var lyricsRepo: LyricsRepository
        private set
    lateinit var libraryStore: LocalLibraryStore
        private set
    lateinit var playerManager: PlayerManager
        private set

    override fun onCreate() {
        super.onCreate()
        innerTube = InnerTubeClient()
        lyricsRepo = LyricsRepository(innerTube.okHttp)
        libraryStore = LocalLibraryStore(this)
        playerManager = PlayerManager(this, innerTube, lyricsRepo, libraryStore)
    }
}
