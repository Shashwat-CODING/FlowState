package com.shashwat.flowstate

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.os.Build
import android.os.CountDownTimer
import android.os.IBinder
import android.util.Log
import android.view.Gravity
import android.view.WindowManager
import android.widget.TextView
import android.widget.LinearLayout
import android.view.View
import android.widget.ProgressBar
import androidx.core.app.NotificationCompat

class BreakOverlayService : Service() {

    companion object {
        const val TAG = "BreakOverlay"
        private val CHANNEL = "com.shashwat.flowstate/accessibility"
        private var isShowingQuote = false

        private val quotes = listOf(
            "Focus beats talent when talent gets distracted.",
            "One goal. One path. No excuses.",
            "Discipline today, success tomorrow.",
            "Stay locked in. You’re closer than you think.",
            "Small focus, big results.",
            "Where focus goes, power grows.",
            "Eyes on the prize. Always.",
            "Your future needs your focus.",
            "Dreams demand attention.",
            "Block the noise. Chase the vision.",
            "Focus is the real superpower.",
            "Consistency + Focus = Progress.",
            "You can’t hit a target you’re not aiming at.",
            "Sacrifice now, shine later.",
            "Stay obsessed or stay average.",
            "Goals don’t work unless you do.",
            "Turn distractions into dust.",
            "Choose progress over comfort.",
            "Focus first. Everything follows.",
            "No shortcuts. Just sharp focus."
        )
        const val CHANNEL_ID = "flowstate_break"
        const val NOTIFICATION_ID = 101
        const val EXTRA_DURATION_MS = "duration_ms"
        const val EXTRA_IS_SECRET = "is_secret"
        var isRunning = false
    }

    private var windowManager: WindowManager? = null
    private var overlayView: android.view.View? = null
    private var timerTextView: TextView? = null
    private var actionButton: android.widget.Button? = null
    private var countdownTimer: CountDownTimer? = null
    private var isSecret = false
    private var returnButton: android.widget.Button? = null // Added for new logic
    private var progressBar: ProgressBar? = null // Added for new logic
    private var totalBreakTime: Long = 0 // Added for new logic
    private var dynamicContext: android.view.ContextThemeWrapper? = null // Made class member

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        isRunning = true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "STOP") {
            stopSelf()
            return START_NOT_STICKY
        }

        val durationMs = intent?.getLongExtra(EXTRA_DURATION_MS, 5L * 60 * 1000) ?: (5L * 60 * 1000)
        isSecret = intent?.getBooleanExtra(EXTRA_IS_SECRET, false) ?: false
        totalBreakTime = durationMs // Initialize totalBreakTime

        // Notification text
        val notifText = if (isSecret) "You didn't earn it." else "Break time! Relax."
        startForeground(NOTIFICATION_ID, buildNotification(notifText))

        // Show overlay
        showOverlay(durationMs)

        return START_NOT_STICKY
    }

    private fun showOverlay(durationMs: Long) {
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        
        // Remove existing if any (to update)
        overlayView?.let {
             try { windowManager?.removeView(it) } catch (_: Exception) {}
        }

        // ─── DYNAMIC THEME CONTEXT ───
        // Wrap the context with the Material3 Dynamic Colors theme
        dynamicContext = android.view.ContextThemeWrapper( // Assign to class member
            this,
            com.google.android.material.R.style.Theme_Material3_DynamicColors_DayNight
        )



        val surfaceContainer = getThemeColor(com.google.android.material.R.attr.colorSurfaceContainer)
        val primaryColor = getThemeColor(com.google.android.material.R.attr.colorPrimary)
        val onSurface = getThemeColor(com.google.android.material.R.attr.colorOnSurface)
        val onPrimary = getThemeColor(com.google.android.material.R.attr.colorOnPrimary)
        val outline = getThemeColor(com.google.android.material.R.attr.colorOutline)

        // ─── BACKGROUND ───
        val bgDrawable = android.graphics.drawable.GradientDrawable().apply {
            shape = android.graphics.drawable.GradientDrawable.RECTANGLE
            cornerRadius = 50f // Pill shape
            setColor(surfaceContainer)
            setStroke(2, outline)
        }

        // ─── HORIZONTAL BAR LAYOUT ───
        val layout = android.widget.LinearLayout(dynamicContext).apply {
            orientation = android.widget.LinearLayout.HORIZONTAL
            background = bgDrawable
            setPadding(20, 14, 20, 14) // Compact horizontal padding
            gravity = Gravity.CENTER_VERTICAL
            elevation = 10f
        }

        // ─── ICON ───
        val iconView = android.widget.ImageView(dynamicContext).apply {
            setImageResource(android.R.drawable.ic_lock_idle_alarm)
            setColorFilter(primaryColor)
            layoutParams = android.widget.LinearLayout.LayoutParams(32, 32).apply {
                marginEnd = 12
            }
        }

        // ─── TIMER TEXT ───
        timerTextView = TextView(dynamicContext).apply {
            textSize = 15f
            setTextColor(onSurface)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            text = "Loading..."
            layoutParams = android.widget.LinearLayout.LayoutParams(
                0, // Use weight
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                weight = 1f // Take remaining space
                marginEnd = 12
            }
        }

        // ─── ACTION BUTTON ───
        val btnDrawable = android.graphics.drawable.GradientDrawable().apply {
            shape = android.graphics.drawable.GradientDrawable.RECTANGLE
            cornerRadius = 40f
            setColor(primaryColor)
        }

        actionButton = android.widget.Button(dynamicContext).apply {
            text = "End"
            textSize = 13f
            setTextColor(onPrimary)
            background = btnDrawable
            isAllCaps = false 
            setPadding(20, 8, 20, 8)
            layoutParams = android.widget.LinearLayout.LayoutParams(
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT,
                android.widget.LinearLayout.LayoutParams.WRAP_CONTENT
            )
            setOnClickListener {
                stopSelf()
            }
        }

        // Add views to layout
        layout.addView(iconView)
        layout.addView(timerTextView)
        layout.addView(actionButton)

        // ─── PARAMS ───
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.CENTER_HORIZONTAL or Gravity.TOP
            y = 150 // Position near top
        }
        
        // Drag Logic
        layout.setOnTouchListener(object : android.view.View.OnTouchListener {
            private var initialX = 0
            private var initialY = 0
            private var initialTouchX = 0f
            private var initialTouchY = 0f
            override fun onTouch(v: android.view.View, event: android.view.MotionEvent): Boolean {
                 when (event.action) {
                    android.view.MotionEvent.ACTION_DOWN -> {
                        initialX = params.x
                        initialY = params.y
                        initialTouchX = event.rawX
                        initialTouchY = event.rawY
                        return true
                    }
                    android.view.MotionEvent.ACTION_MOVE -> {
                        params.x = initialX + (event.rawX - initialTouchX).toInt()
                        params.y = initialY + (event.rawY - initialTouchY).toInt()
                         try { windowManager?.updateViewLayout(layout, params) } catch(_:Exception){}
                        return true
                    }
                }
                return false
            }
        })

        try {
            windowManager?.addView(layout, params)
            overlayView = layout
        } catch (e: Exception) {
            Log.e(TAG, "Failed to add overlay: ${e.message}")
        }

        // ─── TIMER ───
        startTimer(durationMs)
    }

    private fun startTimer(ms: Long) {
        countdownTimer?.cancel()
        countdownTimer = object : CountDownTimer(ms, 1000) {
            override fun onTick(millisUntilFinished: Long) {
                val mins = millisUntilFinished / 60000
                val secs = (millisUntilFinished % 60000) / 1000
                 timerTextView?.text = String.format("%02d:%02d", mins, secs)
            }

            override fun onFinish() {
                if (!isShowingQuote) {
                    isShowingQuote = true
                    showRandomQuote()
                }
            }
        }.start()
    }

    // Helper to resolve theme colors
    fun getThemeColor(attr: Int): Int {
        // Priority 1: Use synced Flutter colors if available
        val configColor = when (attr) {
            com.google.android.material.R.attr.colorSurfaceContainer -> Config.themeSurfaceContainer
            com.google.android.material.R.attr.colorPrimary -> Config.themePrimary
            com.google.android.material.R.attr.colorOnSurface -> Config.themeOnSurface
            com.google.android.material.R.attr.colorOnPrimary -> Config.themeOnPrimary
            com.google.android.material.R.attr.colorOutline -> Config.themeOutline
            else -> 0
        }
        if (configColor != 0) return configColor

        // Priority 2: Resolve from dynamic context (System Material You)
        val typedValue = android.util.TypedValue()
        val theme = dynamicContext?.theme
        if (theme?.resolveAttribute(attr, typedValue, true) == true) {
             return typedValue.data
        }
        
        // Priority 3: Fallback defaults
        return when (attr) {
            com.google.android.material.R.attr.colorSurfaceContainer -> Color.parseColor("#F3EDF7")
            com.google.android.material.R.attr.colorPrimary -> Color.parseColor("#6750A4")
            com.google.android.material.R.attr.colorOnSurface -> Color.parseColor("#1C1B1F")
            com.google.android.material.R.attr.colorOnPrimary -> Color.parseColor("#FFFFFF")
            com.google.android.material.R.attr.colorOutline -> Color.parseColor("#79747E")
            else -> Color.TRANSPARENT
        }
    }

    private fun showRandomQuote() {
        android.os.Handler(android.os.Looper.getMainLooper()).post {
             // Hide timer and button
            timerTextView?.visibility = View.GONE
            actionButton?.visibility = View.GONE
            // If using icon, might want to keep or hide it. Let's hide everything and show just quote.
            (overlayView as? android.view.ViewGroup)?.removeAllViews()
            
            val quoteText = TextView(dynamicContext ?: this).apply {
                text = quotes.random()
                textSize = 16f
                setTextColor(getThemeColor(com.google.android.material.R.attr.colorOnSurface))
                gravity = Gravity.CENTER
                typeface = Typeface.DEFAULT_BOLD
                setPadding(32, 16, 32, 16)
                layoutParams = android.widget.LinearLayout.LayoutParams(
                    android.widget.LinearLayout.LayoutParams.WRAP_CONTENT,
                    android.widget.LinearLayout.LayoutParams.WRAP_CONTENT
                )
            }
             
             (overlayView as? android.view.ViewGroup)?.addView(quoteText)
        }
        
        // Close after 4 seconds
        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
            stopSelf()
        }, 4000)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "FlowState Breaks",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Break notifications"
                enableVibration(true)
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun buildNotification(text: String): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("FlowState")
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setOngoing(true)
            .setAutoCancel(false) // Persistent during break
            .build()
    }

    override fun onDestroy() {
        countdownTimer?.cancel()
        overlayView?.let {
            try { windowManager?.removeView(it) } catch (_: Exception) {}
        }
        isRunning = false
        super.onDestroy()
    }
}
