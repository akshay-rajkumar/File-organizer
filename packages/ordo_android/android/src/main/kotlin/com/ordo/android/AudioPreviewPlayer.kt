package com.ordo.android

import android.media.MediaPlayer
import java.io.File

internal class AudioPreviewPlayer {
    private var player: MediaPlayer? = null
    private var currentPath: String? = null
    private var prepared = false
    private var completed = false

    @Synchronized
    fun prepare(path: String): Map<String, Any?> {
        stop()
        val file = File(path)
        if (!file.exists() || !file.isFile) {
            return mapOf(
                "ok" to false,
                "error" to "Audio file not found.",
            )
        }
        return try {
            val mp = MediaPlayer().apply {
                setDataSource(file.absolutePath)
                prepare()
                setOnCompletionListener {
                    synchronized(this@AudioPreviewPlayer) {
                        completed = true
                    }
                }
            }
            player = mp
            currentPath = file.absolutePath
            prepared = true
            completed = false
            mapOf(
                "ok" to true,
                "durationMs" to mp.duration.coerceAtLeast(0),
                "positionMs" to 0,
                "isPlaying" to false,
            )
        } catch (t: Throwable) {
            stop()
            mapOf(
                "ok" to false,
                "error" to "Could not play audio (${t.javaClass.simpleName}).",
            )
        }
    }

    @Synchronized
    fun play(): Map<String, Any?> {
        val mp = player ?: return getState()
        if (prepared) {
            if (completed) {
                mp.seekTo(0)
                completed = false
            }
            if (!mp.isPlaying) {
                mp.start()
            }
        }
        return getState()
    }

    @Synchronized
    fun pause(): Map<String, Any?> {
        val mp = player ?: return getState()
        if (prepared && mp.isPlaying) {
            mp.pause()
        }
        return getState()
    }

    @Synchronized
    fun seekTo(positionMs: Int): Map<String, Any?> {
        val mp = player ?: return getState()
        if (prepared) {
            val bounded = positionMs.coerceIn(0, mp.duration.coerceAtLeast(0))
            mp.seekTo(bounded)
            completed = false
        }
        return getState()
    }

    @Synchronized
    fun getState(): Map<String, Any?> {
        val mp = player
        if (mp == null || !prepared) {
            return mapOf(
                "ok" to false,
                "durationMs" to 0,
                "positionMs" to 0,
                "isPlaying" to false,
                "completed" to false,
                "path" to currentPath,
            )
        }
        return mapOf(
            "ok" to true,
            "durationMs" to mp.duration.coerceAtLeast(0),
            "positionMs" to mp.currentPosition.coerceAtLeast(0),
            "isPlaying" to mp.isPlaying,
            "completed" to completed,
            "path" to currentPath,
        )
    }

    @Synchronized
    fun stop() {
        prepared = false
        completed = false
        currentPath = null
        try {
            player?.stop()
        } catch (_: Throwable) {}
        try {
            player?.release()
        } catch (_: Throwable) {}
        player = null
    }
}
