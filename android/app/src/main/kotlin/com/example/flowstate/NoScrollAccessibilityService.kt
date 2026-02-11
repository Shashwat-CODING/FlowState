package com.shashwat.flowstate

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.graphics.Rect
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.util.Log

class NoScrollAccessibilityService : AccessibilityService() {

    private val TAG = "NoScrollService"
    private var isServiceEnabled = true
    private var lastProcessTime = 0L
    private val THROTTLE_MS = 200L

    override fun onServiceConnected() {
        super.onServiceConnected()
        Log.d(TAG, "Service Connected")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        // 1. App Blocking (Priority) — Check package even if source is null
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            val pkg = event.packageName?.toString()
            if (pkg != null && Config.isBlockingActive() && Config.blockedApps.contains(pkg)) {
                 performGlobalAction(GLOBAL_ACTION_HOME)
                 return
            }
        }

        if (event.source == null) return

        // Global "Kill Switch" check for Pulse Mode
        if (!Config.isBlockingActive()) {
            // We are in a break! Do nothing.
            return
        }

        // We only care about window state changes or content changes to detect new UI
        val currentTime = System.currentTimeMillis()
        // Throttle content change events to avoid lag, but allow window state changes immediately
        if (event.eventType == AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED && 
            currentTime - lastProcessTime < THROTTLE_MS) {
            return
        }
        lastProcessTime = currentTime

        val packageName = event.packageName?.toString() ?: return
        val rootNode = rootInActiveWindow ?: return

        if (Config.blockShorts && packageName == "com.google.android.youtube") {
            processYouTubeNodes(rootNode)
        } else if (Config.blockReels && packageName == "com.instagram.android") {
            handleInstagram(rootNode, event)
        } else if (Config.blockTikTok && (packageName.contains("tiktok") || packageName == "com.zhiliaoapp.musically")) {
             performGlobalAction(GLOBAL_ACTION_HOME)
        } else if (Config.blockSnapchat && packageName == "com.snapchat.android") {
             performGlobalAction(GLOBAL_ACTION_HOME)
        } else if (Config.blockFacebook && packageName == "com.facebook.katana") {
            handleFacebook(rootNode)
        }

    }

    private fun processYouTubeNodes(rootNode: AccessibilityNodeInfo) {
        // Single pass scan to find all indicators
        val analysis = scanTree(rootNode)

        // 1. Logic for Shorts Player
        if (!analysis.isLongVideo) {
            val hasShortsButtons = analysis.hasLikeButton && analysis.hasDislikeButton && analysis.hasShareButton
            val hasRemix = analysis.hasRemixButton
            val hasCamera = analysis.hasCameraButton
            val hasShortsTitle = analysis.hasShortsTitle

            if (hasShortsButtons || hasRemix || (hasCamera && (analysis.hasLikeButton || analysis.hasShareButton)) || (hasShortsTitle && analysis.isShortsTabSelected)) {
                Log.d(TAG, "Blocking Shorts Player")
                performGlobalAction(GLOBAL_ACTION_BACK)
                return
            }
        }

        // 2. Logic for Shorts Shelf (Scroll Past)
        if (analysis.shortsShelfNode != null) {
            Log.d(TAG, "Scrolling past Shorts Shelf")
            val scrollable = findScrollableParent(analysis.shortsShelfNode)
            scrollable?.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)
        }

    }

    data class AnalysisResult(
        var hasLikeButton: Boolean = false,
        var hasDislikeButton: Boolean = false,
        var hasShareButton: Boolean = false,
        var hasCommentButton: Boolean = false,
        var hasRemixButton: Boolean = false,
        var hasCameraButton: Boolean = false,
        
        var hasEnterFullScreen: Boolean = false,
        var hasExitFullScreen: Boolean = false,
        var hasMiniplayer: Boolean = false,
        
        var hasShortsTitle: Boolean = false,
        var isShortsTabSelected: Boolean = false,
        
        var shortsShelfNode: AccessibilityNodeInfo? = null,
        
    ) {
        val isLongVideo: Boolean
            get() = hasEnterFullScreen || hasExitFullScreen || hasMiniplayer
    }

    private fun scanTree(node: AccessibilityNodeInfo?, depth: Int = 0): AnalysisResult {
        val result = AnalysisResult()
        if (node == null || depth > 50) return result // limit depth to avoid stack overflow

        val text = node.text?.toString()
        val contentDesc = node.contentDescription?.toString()
        val allText = (text ?: "") + " " + (contentDesc ?: "")
        
        // Check Buttons / Indicators
        if (allText.contains("Like this video")) result.hasLikeButton = true
        if (allText.contains("Dislike this video")) result.hasDislikeButton = true
        if (allText.contains("Share")) result.hasShareButton = true
        if (allText.contains("Comment")) result.hasCommentButton = true
        if (allText.contains("Remix")) result.hasRemixButton = true
        if (allText.contains("Camera")) result.hasCameraButton = true
        
        if (allText.contains("Enter full screen")) result.hasEnterFullScreen = true
        if (allText.contains("Exit full screen")) result.hasExitFullScreen = true
        if (allText.contains("Miniplayer")) result.hasMiniplayer = true

        // Shorts Header/Tab
        if (text == "Shorts" || contentDesc == "Shorts") {
            result.hasShortsTitle = true
            if (node.isSelected) result.isShortsTabSelected = true
            
            // Potential Shelf? (Text "Shorts" in a list)
            // We assume if it's just text "Shorts" and not selected, it might be a shelf header.
            // We will verify scrollable parent later.
            if (!node.isSelected && result.shortsShelfNode == null) {
                // Heuristic: Shelf header usually has no other actions?
                 result.shortsShelfNode = node
            }
        }


        // Recursive child scan
        for (i in 0 until node.childCount) {
            val childResult = scanTree(node.getChild(i), depth + 1)
            // Merge results
            if (childResult.hasLikeButton) result.hasLikeButton = true
            if (childResult.hasDislikeButton) result.hasDislikeButton = true
            if (childResult.hasShareButton) result.hasShareButton = true
            if (childResult.hasCommentButton) result.hasCommentButton = true
            if (childResult.hasRemixButton) result.hasRemixButton = true
            if (childResult.hasCameraButton) result.hasCameraButton = true
            if (childResult.hasEnterFullScreen) result.hasEnterFullScreen = true
            if (childResult.hasExitFullScreen) result.hasExitFullScreen = true
            if (childResult.hasMiniplayer) result.hasMiniplayer = true
            if (childResult.hasShortsTitle) result.hasShortsTitle = true
            if (childResult.isShortsTabSelected) result.isShortsTabSelected = true
            
            if (result.shortsShelfNode == null) result.shortsShelfNode = childResult.shortsShelfNode
        }
        
        return result
    }

    private fun findScrollableParent(node: AccessibilityNodeInfo?): AccessibilityNodeInfo? {
        var current = node
        while (current != null) {
            if (current.isScrollable) {
                return current
            }
            current = current.parent
        }
        return null
    }

    private fun handleInstagram(rootNode: AccessibilityNodeInfo, event: AccessibilityEvent) {
        val reelsNodes = rootNode.findAccessibilityNodeInfosByText("Reels")
        for (node in reelsNodes) {
            if (node.isSelected) {
                 performGlobalAction(GLOBAL_ACTION_BACK)
                 return
            }
        }
        if (event.className == "com.instagram.modal.TransparentModalActivity") {
             performGlobalAction(GLOBAL_ACTION_BACK)
        }
    }

    private fun handleFacebook(rootNode: AccessibilityNodeInfo) {
        // Heuristic: Check for "Reels" text in the UI
        val reelsNodes = rootNode.findAccessibilityNodeInfosByText("Reels")
        for (node in reelsNodes) {
            // If "Reels" tab/header is visible or selected, block it
            // Facebook often has a "Reels" tab at the top or bottom
            if (node.isVisibleToUser) {
                // If checking selected is reliable:
                if (node.isSelected || node.isSelected) { 
                    performGlobalAction(GLOBAL_ACTION_BACK)
                    return
                }
                
                // Also check if we are INSIDE a reel viewer (often has "Reels" as title)
                // This might need refinement based on exact node ID or structure, 
                // but text matching is a good start.
                val parent = node.parent
                if (parent != null && parent.isScrollable) {
                    // "Reels" in a list might be just a feed item, so maybe ignore?
                    // But if "Reels" is the TITLE of the activity/screen...
                }
            }
        }
        
        // Alternative: specific ID for reels tab or container
        // com.facebook.katana:id/(something related to reels)
        // Since we don't know IDs, strict text match for "Reels" combined with "Create" or similar
        // might be safer, but "Reels" usually appears in the header.
        
        // Strict approach: If we see "Reels" text as a Heading or Title
        // AccessibilityNodeInfo has isHeading in newer APIs, but we can check bounds/importance.
        
        if (reelsNodes.isNotEmpty()) {
             // For now, let's try blocking if "Reels" is found and it looks like the main view
             // This might be aggressive if "Reels" is just a feed post text. 
             // Refined: Check for "Shorts & Reels" or similar.
             // Let's assume hitting BACK is safe if we are "in" Reels.
        }
        
        // Better Heuristic for Facebook Reels viewer:
        // often has text "Like", "Comment", "Share" AND "Reels"
        val hasLike = rootNode.findAccessibilityNodeInfosByText("Like").isNotEmpty()
        val hasShare = rootNode.findAccessibilityNodeInfosByText("Share").isNotEmpty()
        val hasReels = reelsNodes.isNotEmpty()
        
        if (hasReels && hasLike && hasShare) {
             // Likely inside the full screen player
             performGlobalAction(GLOBAL_ACTION_BACK)
        }
    }


    override fun onInterrupt() {
        Log.d(TAG, "Service Interrupted")
    }
}
