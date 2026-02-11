package com.shashwat.flowstate

import android.content.Context

object Config {
    // Blocking Settings
    var blockShorts = true
    var blockReels = true
    var blockTikTok = true
    var blockSnapchat = true
    var blockFacebook = true

    // Modes
    const val MODE_FLOW = 0 // Total Block — no breaks
    const val MODE_PULSE = 1 // Auto 55-min work / 5-min break cycle
    const val MODE_CUSTOM = 2 // Manual or Timer based
    var currentMode = MODE_FLOW

    // Pulse Mode Timing
    var workDurationMs = 55L * 60 * 1000  // Default 55 minutes
    var breakDurationMs = 5L * 60 * 1000  // Default 5 minutes
    
    val cycleDurationMs: Long
        get() = workDurationMs + breakDurationMs

    // Pulse Mode State
    var cycleStartTime: Long = 0L  // When the current work cycle began
    var isSecretBreak: Boolean = false

    // Custom Mode State
    var customEndTime: Long = 0L
    var isCustomBlockingActive: Boolean = false

    // Theme Colors (Synced from Flutter)
    var themeSeedColor: Int = 0
    var themeSurfaceContainer: Int = 0
    var themeOnSurface: Int = 0
    var themePrimary: Int = 0
    var themeOnPrimary: Int = 0
    var themeOutline: Int = 0

    // Blocklists
    var blockedApps = mutableSetOf<String>()

    private const val PREF_NAME = "FlowStateConfig"
    private const val PREF_BLOCKED_APPS = "blocked_apps"
    // private const val PREF_BLOCKED_NOTIFS = "blocked_notifs"

    fun load(context: Context) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        blockedApps = prefs.getStringSet(PREF_BLOCKED_APPS, emptySet())?.toMutableSet() ?: mutableSetOf()
        // Load Custom Mode state if needed, but Flutter handles re-init usually.
    }

    fun save(context: Context) {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putStringSet(PREF_BLOCKED_APPS, blockedApps)
            // .putStringSet(PREF_BLOCKED_NOTIFS, blockedNotifications)
            .apply()
    }

    /**
     * Returns true when content blocking should be active (i.e. the user should NOT see shorts/reels).
     * In Flow Mode: always true.
     * In Pulse Mode: true during work phase, false during break phase.
     * In Custom Mode: true if manual toggle ON or Timer is running.
     */
    fun isBlockingActive(): Boolean {
        if (currentMode == MODE_FLOW) return true
        if (currentMode == MODE_CUSTOM) {
             if (customEndTime > 0L) {
                 if (System.currentTimeMillis() < customEndTime) return true
                 // Timer expired
                 customEndTime = 0L
                 isCustomBlockingActive = false
                 return false
             }
             return isCustomBlockingActive
        }
        if (cycleStartTime == 0L) return true // Not started yet

        val elapsed = System.currentTimeMillis() - cycleStartTime
        val positionInCycle = elapsed % cycleDurationMs

        // 0..workDuration = WORK (blocking ON), work..cycle = BREAK (blocking OFF)
        return positionInCycle < workDurationMs
    }

    /**
     * Returns true if a break is currently active.
     */
    fun isBreakActive(): Boolean {
        if (currentMode != MODE_PULSE || cycleStartTime == 0L) return false
        val elapsed = System.currentTimeMillis() - cycleStartTime
        val positionInCycle = elapsed % cycleDurationMs
        return positionInCycle >= workDurationMs
    }

    /**
     * Returns remaining time in the current phase (work or break) in milliseconds.
     */
    fun timeRemainingInPhase(): Long {
        if (currentMode != MODE_PULSE || cycleStartTime == 0L) return 0
        val elapsed = System.currentTimeMillis() - cycleStartTime
        val positionInCycle = elapsed % cycleDurationMs

        return if (positionInCycle < workDurationMs) {
            // In work phase — time until break
            workDurationMs - positionInCycle
        } else {
            // In break phase — time until work resumes
            cycleDurationMs - positionInCycle
        }
    }

    /**
     * Start the auto-cycle when Pulse mode is selected.
     */
    fun startPulseCycle() {
        cycleStartTime = System.currentTimeMillis()
    }

    /**
     * Force an instant break by manipulating the cycle start time
     * so the current position falls at the start of the break phase.
     */
    fun forceBreak() {
        // Set cycleStartTime so that (now - cycleStartTime) % CYCLE = WORK_DURATION
        // i.e. we are exactly at the start of a break
        cycleStartTime = System.currentTimeMillis() - workDurationMs
    }

    /**
     * Get break status map for Flutter.
     */
    fun getBreakStatus(): Map<String, Any> {
        return mapOf(
            "isBreak" to isBreakActive(),
            "timeRemaining" to timeRemainingInPhase(),
            "isBlocking" to isBlockingActive()
        )
    }
}
