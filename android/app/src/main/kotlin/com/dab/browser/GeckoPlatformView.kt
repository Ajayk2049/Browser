package com.dab.browser

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.autofill.AutofillManager
import android.widget.FrameLayout
import androidx.swiperefreshlayout.widget.SwipeRefreshLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.mozilla.geckoview.*

class GeckoPlatformView(
    context: Context,
    id: Int,
    creationParams: Map<String?, Any?>?,
    messenger: BinaryMessenger
) : PlatformView, MethodChannel.MethodCallHandler {

    companion object {
        private val downloadExtensions = listOf(
            ".apk", ".zip", ".rar", ".7z", ".tar", ".gz", ".bin", ".iso",
            ".pdf", ".dmg", ".exe", ".torrent"
        )
        private val mediaExtensions = listOf(
            ".mp4", ".mkv", ".webm", ".avi", ".mov", ".m4a", ".mp3", ".aac",
            ".wav", ".flac", ".ogg", ".opus", ".m3u8", ".ts"
        )
    }

    private val geckoContext: Context = context
    private val rootContainer: FrameLayout = FrameLayout(context).apply {
        clipChildren = true
        clipToPadding = true
    }
    private val geckoView = RefreshAwareGeckoView(context)
    /** Pull-to-refresh container; only pulls while the touched scroller is at the top. */
    private val pullToRefresh: SwipeRefreshLayout =
        object : SwipeRefreshLayout(context) {
            private var isMultiTouchGesture = false
            private var lastTouchScreenY = 0f
            private var activeTouchPointerId = MotionEvent.INVALID_POINTER_ID
            private val screenLoc = IntArray(2)

            override fun canChildScrollUp(): Boolean =
                pageScrollY > 0 || isContentFullScreen || !geckoView.canOverscrollTop()

            override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
                trackChromeScrollTouch(ev)
                return super.dispatchTouchEvent(ev)
            }

            private fun pointerScreenY(ev: MotionEvent, pointerIndex: Int): Float {
                getLocationOnScreen(screenLoc)
                return ev.getY(pointerIndex) + screenLoc[1]
            }

            private fun trackChromeScrollTouch(ev: MotionEvent) {
                when (ev.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        isMultiTouchGesture = false
                        activeTouchPointerId = ev.getPointerId(0)
                        lastTouchScreenY = pointerScreenY(ev, 0)
                        scrollDragAccumPx = 0f
                    }
                    MotionEvent.ACTION_POINTER_DOWN -> {
                        isMultiTouchGesture = true
                        scrollDragAccumPx = 0f
                    }
                    MotionEvent.ACTION_MOVE -> {
                        if (isMultiTouchGesture || ev.pointerCount > 1 || isContentFullScreen || isRefreshing) return
                        val idx = ev.findPointerIndex(activeTouchPointerId)
                        if (idx < 0) return
                        val screenY = pointerScreenY(ev, idx)
                        val deltaY = lastTouchScreenY - screenY
                        lastTouchScreenY = screenY
                        handleScrollDragDelta(deltaY)
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        activeTouchPointerId = MotionEvent.INVALID_POINTER_ID
                        scrollDragAccumPx = 0f
                    }
                }
            }

            override fun onInterceptTouchEvent(ev: MotionEvent): Boolean {
                when (ev.actionMasked) {
                    MotionEvent.ACTION_DOWN -> isMultiTouchGesture = false
                    MotionEvent.ACTION_POINTER_DOWN -> isMultiTouchGesture = true
                }
                // A pinch-to-zoom must not be mistaken for a pull-down refresh.
                return !isMultiTouchGesture && super.onInterceptTouchEvent(ev)
            }
        }
    @Volatile private var pageScrollY: Int = 0
    private var isContentFullScreen: Boolean = false
    private var isChromeVisible: Boolean = true
    private var scrollDragAccumPx: Float = 0f
    private var lastCompositorScrollY: Float = 0f
    private var lastChromeToggleAtMs: Long = 0L
    private val scrollHideThresholdPx: Float = 48f * context.resources.displayMetrics.density
    private val scrollShowThresholdPx: Float = 32f * context.resources.displayMetrics.density
    private val topBarOffsetPx: Float = 60f * context.resources.displayMetrics.density
    /** Height of the app's bottom browser bar in px (matches Flutter's 65dp). */
    private val bottomBarHeightPx: Int = (65f * context.resources.displayMetrics.density + 0.5f).toInt()
    /** Current system navigation-bar inset reported by Flutter. */
    private var bottomInsetPx: Int = 0
    private var keyboardOpen: Boolean = false
    private var lastDynamicToolbarMaxHeight: Int = -1
    private val refreshTimeout = Runnable { pullToRefresh.isRefreshing = false }
    private val isPrivateMode: Boolean = creationParams?.get("isPrivate") as? Boolean ?: false
    private val session = GeckoSession(
        GeckoSessionSettings.Builder()
            .usePrivateMode(isPrivateMode)
            .useTrackingProtection(true)
            .suspendMediaWhenInactive(!BrowserBehaviorStore.backgroundPlayEnabled)
            .build()
    )
    private val channel = MethodChannel(messenger, "com.dab/geckoview_$id")
    private var runtime: GeckoRuntime? = null
    private var currentTitle: String = ""
    private var currentPageUrl: String = ""
    /** Last user-intended destination, preserved across errors and blank commits. */
    private var requestedUrl: String = ""
    private var loadInProgress: Boolean = false
    private var loadFailed: Boolean = false
    private var committedOk: Boolean = false
    /// Tab selection state (true while this tab is the visible tab in the browser).
    private var isTabActive: Boolean = creationParams?.get("isActive") as? Boolean ?: true
    /// App visibility state, independent from tab selection.
    private var isAppForeground: Boolean = creationParams?.get("isAppForeground") as? Boolean ?: true
    private var isDesktopMode: Boolean = creationParams?.get("isDesktopMode") as? Boolean ?: false
    @Volatile private var needsSessionRecovery: Boolean = false
    @Volatile private var surfaceDestroyedSinceResume: Boolean = false
    @Volatile private var keptActiveAcrossPause: Boolean = false
    /** Last effective (tabVisible && appForeground) state applied to the session. */
    private var lastEffectiveActive: Boolean = false
    /** Last native chrome translation target, to avoid redundant relayouts. */
    private var lastChromeTranslationY: Float = Float.NaN
    private var guardedSurfaceView: SurfaceView? = null
    /** Previous runtime TLS setting while a one-shot "proceed anyway" is active. */
    private var previousInsecureSetting: Int? = null
    private val resetInsecureBypassRunnable = Runnable { restoreInsecureSetting() }

    init {
        channel.setMethodCallHandler(this)
        setupPullToRefresh(creationParams)
        val initialInsetDp = (creationParams?.get("bottomInset") as? Number)?.toFloat() ?: 0f
        bottomInsetPx = (initialInsetDp * context.resources.displayMetrics.density + 0.5f).toInt()
        keyboardOpen = creationParams?.get("keyboardOpen") as? Boolean ?: false
        applyDynamicToolbarMetrics()
        geckoView.autofillEnabled = true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            geckoView.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
        }
        runtime = GeckoRuntimeProvider.get(context)
        applyDesktopModeSettings()
        session.open(runtime!!)
        if (isTabActive) {
            attachSessionIfNeeded()
        } else {
            setContentVisible(false)
        }
        ExtensionManager.attachSession(session)
        val effectiveActive = isTabActive && isAppForeground
        android.util.Log.d("NavPerf", "Session opened, tabActive=$isTabActive appForeground=$isAppForeground")
        session.setActive(effectiveActive)
        session.setPriorityHint(if (effectiveActive) GeckoSession.PRIORITY_HIGH else GeckoSession.PRIORITY_DEFAULT)
        lastEffectiveActive = effectiveActive

        geckoView.isFocusable = true
        geckoView.isFocusableInTouchMode = true
        geckoView.descendantFocusability = ViewGroup.FOCUS_AFTER_DESCENDANTS
        geckoView.setOnTouchListener { v, event ->
            if (event.action == MotionEvent.ACTION_DOWN && !v.hasFocus()) {
                v.requestFocus()
            }
            false
        }

        setupDelegates()
        BrowserMediaCoordinator.register(this, geckoContext)

        val fontFactor = (creationParams?.get("fontSizeFactor") as? Number)?.toFloat() ?: 1.0f
        runtime?.settings?.fontSizeFactor = fontFactor

        val initialUrl = creationParams?.get("initialUrl") as? String
        if (!initialUrl.isNullOrEmpty()) {
            if (isDisplayableWebUrl(initialUrl)) requestedUrl = initialUrl
            loadInProgress = true
            session.loadUri(initialUrl)
        }
    }

    /**
     * Shows or hides this tab's whole platform-view container.
     *
     * A GeckoView owns a SurfaceView; releaseSession() alone leaves its last
     * composited frame in the Android view hierarchy. SurfaceFlinger can then
     * composite that stale surface above Flutter-only screens (Settings,
     * Downloads, ...) after a tab switch or a rotation, making the previous web
     * page bleed over them. Hiding the container removes the surface from the
     * composite while the tab is in the background.
     */
    private fun setContentVisible(visible: Boolean) {
        val target = if (visible) View.VISIBLE else View.GONE
        if (rootContainer.visibility != target) rootContainer.visibility = target
        if (geckoView.visibility != target) geckoView.visibility = target
        // SurfaceView broadcasts visibility through the Android view hierarchy,
        // but GeckoView's surface keeps its last layer visible on some devices
        // when only an ancestor turns GONE. Toggle the SurfaceView itself too.
        val surface = findSurfaceView(geckoView)
        if (surface != null && surface.visibility != target) {
            surface.visibility = target
        }
        android.util.Log.d(
            "NavPerf",
            "setContentVisible visible=$visible root=${rootContainer.visibility} " +
                "gecko=${geckoView.visibility} surface=${surface?.visibility}",
        )
    }

    private fun attachSessionIfNeeded() {
        // This is only called for the selected tab (or right after a forced
        // load), so make sure a view hidden by a previous background state is
        // visible again before the session is attached.
        setContentVisible(true)
        if (geckoView.session !== session) {
            geckoView.setSession(session)
        }
        wrapPrivateAutofillDelegate()
        attachBackgroundSurfaceGuard()
    }

    private fun attachBackgroundSurfaceGuard() {
        val sv = findSurfaceView(geckoView) ?: return
        if (guardedSurfaceView === sv) return
        guardedSurfaceView = sv
        sv.holder.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) {
                android.util.Log.d("NavPerf", "SurfaceView.surfaceCreated tabActive=$isTabActive appFg=$isAppForeground destroyedBefore=$surfaceDestroyedSinceResume")
                if (surfaceDestroyedSinceResume && isTabActive && isAppForeground && session.isOpen) {
                    surfaceDestroyedSinceResume = false
                    geckoView.post { forceRepaintAfterSurfaceRestore() }
                }
            }
            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
                android.util.Log.d("NavPerf", "SurfaceView.surfaceChanged ${width}x$height tabActive=$isTabActive appFg=$isAppForeground pip=${BrowserMediaCoordinator.isInPipMode}")
                if (surfaceDestroyedSinceResume && isTabActive && isAppForeground && session.isOpen) {
                    surfaceDestroyedSinceResume = false
                    geckoView.post { forceRepaintAfterSurfaceRestore() }
                }
            }
            override fun surfaceDestroyed(holder: SurfaceHolder) {
                android.util.Log.d("NavPerf", "SurfaceView.surfaceDestroyed tabActive=$isTabActive appFg=$isAppForeground pip=${BrowserMediaCoordinator.isInPipMode}")
                surfaceDestroyedSinceResume = true
                // GeckoView's own SurfaceView callback invokes setActive(false) when the
                // Android surface is torn down on backgrounding/screen lock (before onStop fires).
                // Re-assert active playback immediately if background play is keeping media alive.
                geckoView.post {
                    if (isTabActive &&
                        session.isOpen &&
                        BrowserMediaCoordinator.shouldKeepSessionAliveOnPause(session)
                    ) {
                        keptActiveAcrossPause = true
                        session.setActive(true)
                        session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
                    }
                }
            }
        })
    }

    private fun forceRepaintAfterSurfaceRestore() {
        if (!isTabActive || !isAppForeground || !session.isOpen) return
        if (geckoView.session !== session) {
            attachSessionIfNeeded()
        }
        if (!BrowserMediaCoordinator.isInPipMode && keptActiveAcrossPause) {
            // Re-toggle active state once on the newly created SurfaceView so Gecko's
            // compositor commits a frame instead of leaving rootContainer's white background visible.
            keptActiveAcrossPause = false
            session.setActive(false)
        }
        session.setActive(true)
        session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
        geckoView.invalidate()
        geckoView.requestLayout()
    }

    /**
     * One-shot TLS bypass: the user chose "Proceed anyway" for this navigation.
     * The runtime setting is global, so restore the previous value as soon as the
     * page stops loading (or after 30 s) to ensure the warning is shown again on
     * every subsequent visit.
     */
    private fun beginInsecureBypass() {
        val settings = runtime?.settings ?: return
        if (previousInsecureSetting == null) {
            previousInsecureSetting = settings.allowInsecureConnections
        }
        settings.allowInsecureConnections = GeckoRuntimeSettings.ALLOW_ALL
        geckoView.removeCallbacks(resetInsecureBypassRunnable)
        geckoView.postDelayed(resetInsecureBypassRunnable, 30_000L)
    }

    private fun restoreInsecureSetting() {
        val previous = previousInsecureSetting ?: return
        previousInsecureSetting = null
        geckoView.removeCallbacks(resetInsecureBypassRunnable)
        try {
            runtime?.settings?.allowInsecureConnections = previous
        } catch (_: Exception) {}
    }

    private fun findSurfaceView(root: ViewGroup): SurfaceView? {
        for (i in 0 until root.childCount) {
            when (val child = root.getChildAt(i)) {
                is SurfaceView -> return child
                is ViewGroup -> findSurfaceView(child)?.let { return it }
            }
        }
        return null
    }

    private fun setupPullToRefresh(params: Map<String?, Any?>?) {
        (params?.get("surfaceColor") as? Number)?.let {
            rootContainer.setBackgroundColor(it.toInt())
        }
        (params?.get("refreshColor") as? Number)?.let {
            pullToRefresh.setColorSchemeColors(it.toInt())
        }
        (params?.get("refreshBackgroundColor") as? Number)?.let {
            pullToRefresh.setProgressBackgroundColorSchemeColor(it.toInt())
        }
        pullToRefresh.addView(
            geckoView,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        rootContainer.addView(
            pullToRefresh,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
        )
        pullToRefresh.setOnRefreshListener { startPullToRefresh() }
        pullToRefresh.translationY = topBarOffsetPx
        lastChromeTranslationY = topBarOffsetPx
    }

    /**
     * Retries the last user-intended destination. A plain reload is used only
     * when a page actually committed successfully; hung, failed or blank
     * navigations re-navigate to [requestedUrl] instead of reloading
     * about:blank. A killed/crashed session is reopened first.
     */
    private fun retryNavigation() {
        if (needsSessionRecovery || !session.isOpen) {
            needsSessionRecovery = false
            recoverSession()
            return
        }
        val target = requestedUrl
        if ((loadInProgress || loadFailed || !committedOk) && target.isNotEmpty()) {
            loadFailed = false
            committedOk = false
            loadInProgress = true
            session.loadUri(target)
        } else {
            session.reload()
        }
    }

    private fun startPullToRefresh() {
        if (isContentFullScreen) {
            pullToRefresh.isRefreshing = false
            return
        }
        android.util.Log.d("NavPerf", "Pull-to-refresh triggered (scrollY=$pageScrollY)")
        // Never leave the spinner spinning if the page never reports a stop
        // (e.g. the session died without a navigation event).
        geckoView.removeCallbacks(refreshTimeout)
        geckoView.postDelayed(refreshTimeout, 12_000)
        retryNavigation()
    }

    private fun finishPullToRefresh() {
        geckoView.removeCallbacks(refreshTimeout)
        if (pullToRefresh.isRefreshing) {
            pullToRefresh.isRefreshing = false
            android.util.Log.d("NavPerf", "Pull-to-refresh finished")
        }
    }

    private fun bottomChromeHeightPx(): Int =
        if (keyboardOpen) 0 else bottomBarHeightPx + bottomInsetPx

    /**
     * Tell Gecko how much of the surface the app chrome occupies so the page's
     * layout viewport (and 100dvh/svh) fits between the address bar and the
     * bottom bar instead of the whole screen.
     */
    private fun applyDynamicToolbarMetrics() {
        val maxHeight = if (isContentFullScreen) 0 else topBarOffsetPx.toInt() + bottomChromeHeightPx()
        if (maxHeight != lastDynamicToolbarMaxHeight) {
            lastDynamicToolbarMaxHeight = maxHeight
            // This API resets the fixed-bottom offset internally; reapply below.
            geckoView.setDynamicToolbarMaxHeight(maxHeight)
        }
        applyVerticalClipping()
    }

    /**
     * Lift bottom-fixed page content above the bottom bar while the chrome is
     * visible and let it descend back to the screen edge as the bar slides out
     * (the same model Firefox uses for its dynamic toolbars).
     */
    private fun applyVerticalClipping() {
        if (isContentFullScreen || lastDynamicToolbarMaxHeight <= 0) {
            geckoView.setVerticalClipping(0)
            return
        }
        val progress = if (topBarOffsetPx <= 0f) {
            1f
        } else {
            (pullToRefresh.translationY / topBarOffsetPx).coerceIn(0f, 1f)
        }
        // While hidden, let fixed content descend by the height of the chrome
        // that slid away, but keep the system navigation inset reserved.
        val hideable = topBarOffsetPx.toInt() + (if (keyboardOpen) 0 else bottomBarHeightPx)
        geckoView.setVerticalClipping(-((hideable * (1f - progress)).toInt()))
    }

    private fun updateChromeTranslation(visible: Boolean, animate: Boolean = true) {
        val targetY = if (isContentFullScreen || BrowserMediaCoordinator.isInPipMode || !visible) 0f else topBarOffsetPx
        if (!animate &&
            lastChromeTranslationY == targetY &&
            kotlin.math.abs(pullToRefresh.translationY - targetY) < 0.5f
        ) {
            applyVerticalClipping()
            return
        }
        lastChromeTranslationY = targetY
        pullToRefresh.animate().cancel()
        if (animate) {
            pullToRefresh.animate()
                .translationY(targetY)
                .setDuration(200L)
                .setInterpolator(android.view.animation.DecelerateInterpolator())
                .setUpdateListener { applyVerticalClipping() }
                .withEndAction {
                    applyVerticalClipping()
                    geckoView.requestLayout()
                }
                .start()
        } else {
            pullToRefresh.translationY = targetY
            applyVerticalClipping()
            geckoView.requestLayout()
        }
    }

    private fun setChromeVisible(visible: Boolean, notifyFlutter: Boolean = true) {
        val target = if (isContentFullScreen) true else visible
        if (isChromeVisible == target) {
            if (!notifyFlutter) updateChromeTranslation(target, animate = true)
            return
        }
        isChromeVisible = target
        scrollDragAccumPx = 0f
        lastChromeToggleAtMs = android.os.SystemClock.uptimeMillis()
        updateChromeTranslation(target, animate = true)
        if (notifyFlutter) {
            invokeFlutter("onChromeVisibilityChanged", mapOf("visible" to target))
        }
    }

    private fun handleScrollDragDelta(deltaY: Float) {
        if (android.os.SystemClock.uptimeMillis() - lastChromeToggleAtMs < 400L) {
            scrollDragAccumPx = 0f
            return
        }
        if (geckoView.isContentHandlingTouch() || !geckoView.canScrollVerticallyInGesture()) {
            scrollDragAccumPx = 0f
            return
        }
        if ((deltaY > 0f && scrollDragAccumPx < 0f) || (deltaY < 0f && scrollDragAccumPx > 0f)) {
            scrollDragAccumPx = 0f
        }
        scrollDragAccumPx += deltaY
        if (scrollDragAccumPx >= scrollHideThresholdPx) {
            setChromeVisible(false)
        } else if (scrollDragAccumPx <= -scrollShowThresholdPx) {
            setChromeVisible(true)
        }
    }

    private fun wrapPrivateAutofillDelegate() {
        if (!isPrivateMode) return
        val base = session.autofillDelegate ?: return
        if (base is PrivateAutofillDelegate) return
        session.autofillDelegate = PrivateAutofillDelegate(geckoContext, base)
    }

    private class PrivateAutofillDelegate(
        private val context: Context,
        private val delegate: Autofill.Delegate
    ) : Autofill.Delegate {
        override fun onSessionCommit(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) {
            // Never commit credentials to Android Autofill save prompts from Private tabs.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                try {
                    context.getSystemService(AutofillManager::class.java)?.cancel()
                } catch (_: Throwable) {}
            }
        }
        override fun onNodeAdd(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) = delegate.onNodeAdd(session, node, data)
        override fun onNodeRemove(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) = delegate.onNodeRemove(session, node, data)
        override fun onNodeUpdate(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) = delegate.onNodeUpdate(session, node, data)
        override fun onNodeFocus(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) = delegate.onNodeFocus(session, node, data)
        override fun onNodeBlur(session: GeckoSession, node: Autofill.Node, data: Autofill.NodeData) = delegate.onNodeBlur(session, node, data)
    }

    private fun applyDesktopModeSettings() {
        session.settings.userAgentMode = if (isDesktopMode) {
            GeckoSessionSettings.USER_AGENT_MODE_DESKTOP
        } else {
            GeckoSessionSettings.USER_AGENT_MODE_MOBILE
        }
        session.settings.viewportMode = if (isDesktopMode) {
            GeckoSessionSettings.VIEWPORT_MODE_DESKTOP
        } else {
            GeckoSessionSettings.VIEWPORT_MODE_MOBILE
        }
    }

    /** Locations that may become the tab's displayed/requested URL. */
    private fun isDisplayableWebUrl(url: String): Boolean {
        val lower = url.lowercase()
        return lower.startsWith("http://") ||
            lower.startsWith("https://") ||
            lower.startsWith("file:") ||
            lower.startsWith("data:")
    }

    /** about:blank is only a tab location when the user explicitly loaded it. */
    private fun isDisplayableLocation(url: String): Boolean =
        isDisplayableWebUrl(url) || (url == "about:blank" && requestedUrl == "about:blank")

    private fun isDownloadable(url: String): Boolean {
        val clean = url.substringBefore('?').substringBefore('#')
        return downloadExtensions.any { clean.endsWith(it) } || url.contains(".torrent")
    }

    private fun isMediaStream(url: String): Boolean {
        val clean = url.substringBefore('?').substringBefore('#')
        return mediaExtensions.any { clean.endsWith(it) } ||
                url.contains("googlevideo.com/videoplayback") ||
                url.contains("/hls/") || url.contains(".m3u8?")
    }

    private fun isSearchOrUiMedia(url: String, pageUrl: String): Boolean {
        val u = url.lowercase()
        val p = pageUrl.lowercase()
        if (u.contains("gstatic.com/") || u.contains("translate.google.") || u.contains("google.com/speech-api")) {
            return true
        }
        return p.contains("google.") && p.contains("/search") ||
            p.contains("bing.com/search") ||
            p.contains("duckduckgo.com/") ||
            p.contains("search.brave.com/") ||
            p.contains("startpage.com/")
    }

    private fun getMediaType(url: String): String {
        return if (url.contains("audio") || url.endsWith(".mp3") || url.endsWith(".m4a") || url.endsWith(".aac")) "audio"
        else if (url.contains(".m3u8") || url.contains("/hls/")) "stream"
        else "video"
    }

    private fun invokeFlutter(method: String, arguments: Any?) {
        if (android.os.Looper.myLooper() == android.os.Looper.getMainLooper()) {
            channel.invokeMethod(method, arguments)
        } else {
            geckoView.post { channel.invokeMethod(method, arguments) }
        }
    }

    private fun requestAppLinkPrompt(
        payload: Map<String, Any?>,
        onDecision: (Boolean) -> Unit,
        attempt: Int = 0
    ) {
        geckoView.post {
            channel.invokeMethod("onAppLinkPrompt", payload, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    val map = result as? Map<*, *>
                    onDecision(map?.get("openInApp") as? Boolean ?: false)
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    onDecision(false)
                }

                override fun notImplemented() {
                    if (attempt < 3) {
                        geckoView.postDelayed({ requestAppLinkPrompt(payload, onDecision, attempt + 1) }, 120L)
                    } else {
                        onDecision(false)
                    }
                }
            })
        }
    }

    private tailrec fun Context.findActivity(): Activity? = when (this) {
        is Activity -> this
        is ContextWrapper -> baseContext.findActivity()
        else -> null
    }

    private fun setupDelegates() {
        geckoContext.findActivity()?.let { activity ->
            session.selectionActionDelegate = BrowserSelectionActionDelegate(activity) { text ->
                invokeFlutter("onSearchSelectedText", mapOf("text" to text))
            }
            session.promptDelegate = BrowserPromptDelegate(activity)
            session.permissionDelegate = BrowserPermissionDelegate(activity, isPrivateMode) { host, key ->
                invokeFlutter("onSitePermissionGranted", mapOf("host" to host, "permission" to key))
            }
        }
        session.mediaSessionDelegate = BrowserMediaCoordinator.createDelegate(geckoContext, session, isPrivateMode)
        session.printDelegate = object : GeckoSession.PrintDelegate {
            override fun onPrintWithStatus(pdfStream: java.io.InputStream): GeckoResult<Boolean> {
                val activity = geckoContext.findActivity() ?: return GeckoResult.fromValue(false)
                val out = GeckoResult<Boolean>()
                CoroutineScope(Dispatchers.Main).launch {
                    val ok = BrowserPageActionHelper.printPdfStream(activity, pdfStream, currentTitle)
                    out.complete(ok)
                }
                return out
            }
        }
        session.scrollDelegate = object : GeckoSession.ScrollDelegate {
            override fun onScrollChanged(s: GeckoSession, scrollX: Int, scrollY: Int) {
                // Drives pull-to-refresh gating: a pull only starts at the top.
                val prev = pageScrollY
                pageScrollY = scrollY.coerceAtLeast(0)
                if (prev > 8 && pageScrollY == 0) setChromeVisible(true)
            }
        }
        session.compositorScrollDelegate = object : GeckoSession.CompositorScrollDelegate {
            override fun onScrollChanged(
                s: GeckoSession,
                update: GeckoSession.ScrollPositionUpdate
            ) {
                val prevY = lastCompositorScrollY
                val y = update.scrollY
                lastCompositorScrollY = y
                // Only auto-reveal via compositor when user momentum/scroll returns to top.
                if (update.source == GeckoSession.ScrollPositionUpdate.SOURCE_USER_INTERACTION &&
                    prevY > 8f && y <= 2f
                ) {
                    setChromeVisible(true)
                }
            }
        }
        session.navigationDelegate = object : GeckoSession.NavigationDelegate {
            override fun onLocationChange(
                s: GeckoSession,
                url: String?,
                perms: MutableList<GeckoSession.PermissionDelegate.ContentPermission>,
                hasUserGesture: Boolean
            ) {
                val location = url ?: ""
                // Ignore about:neterror/about:blank commits and external app
                // schemes: they must never overwrite the tab's URL or address bar.
                if (!isDisplayableLocation(location)) return
                currentPageUrl = location
                requestedUrl = location
                invokeFlutter("onLocationChange", mapOf("url" to location))
            }

            override fun onCanGoBack(s: GeckoSession, canGoBack: Boolean) {
                invokeFlutter("onCanGoBack", mapOf("canGoBack" to canGoBack))
            }

            override fun onCanGoForward(s: GeckoSession, canGoForward: Boolean) {
                invokeFlutter("onCanGoForward", mapOf("canGoForward" to canGoForward))
            }

            override fun onLoadRequest(
                s: GeckoSession,
                request: GeckoSession.NavigationDelegate.LoadRequest
            ): GeckoResult<AllowOrDeny>? {
                val uri = request.uri
                val lower = uri.lowercase()
                if (lower.startsWith("blob:") || lower.startsWith("data:")) {
                    return GeckoResult.fromValue(AllowOrDeny.ALLOW)
                }
                if (lower.startsWith("magnet:") || isDownloadable(lower)) {
                    invokeFlutter("onDownloadPrompt", mapOf("url" to uri))
                    return GeckoResult.fromValue(AllowOrDeny.DENY)
                }
                val originUrl = request.triggerUri?.takeIf { it.isNotBlank() } ?: currentPageUrl
                if (ExternalAppLinkHandler.handleExternalUrl(
                        geckoContext.findActivity(),
                        uri,
                        currentPageUrl = originUrl,
                        onPromptUi = { payload, onDecision -> requestAppLinkPrompt(payload, onDecision) }
                    ) { fallback ->
                        geckoView.post { session.loadUri(fallback) }
                    }
                ) {
                    return GeckoResult.fromValue(AllowOrDeny.DENY)
                }
                if (isMediaStream(lower) && !isSearchOrUiMedia(uri, currentPageUrl)) {
                    invokeFlutter("onMediaDetected", mapOf("url" to uri, "title" to currentTitle.ifEmpty { "Media Stream" }, "type" to getMediaType(lower)))
                }
                return GeckoResult.fromValue(AllowOrDeny.ALLOW)
            }

            override fun onNewSession(s: GeckoSession, uri: String): GeckoResult<GeckoSession>? {
                val lower = uri.lowercase()
                if (lower.startsWith("magnet:") || isDownloadable(lower)) {
                    invokeFlutter("onDownloadPrompt", mapOf("url" to uri))
                    return null
                }
                if (ExternalAppLinkHandler.handleExternalUrl(
                        geckoContext.findActivity(),
                        uri,
                        currentPageUrl = currentPageUrl,
                        onPromptUi = { payload, onDecision -> requestAppLinkPrompt(payload, onDecision) }
                    ) { fallback ->
                        geckoView.post { session.loadUri(fallback) }
                    }
                ) {
                    return null
                }
                if (isMediaStream(lower) && !isSearchOrUiMedia(uri, currentPageUrl)) {
                    invokeFlutter("onMediaDetected", mapOf("url" to uri, "title" to currentTitle.ifEmpty { "Media Stream" }, "type" to getMediaType(lower)))
                }
                session.loadUri(uri)
                return null
            }

            override fun onLoadError(s: GeckoSession, uri: String?, error: WebRequestError): GeckoResult<String>? {
                loadInProgress = false
                loadFailed = true
                restoreInsecureSetting()
                val errorKey = when (error.code) {
                    WebRequestError.ERROR_OFFLINE -> "OFFLINE"
                    WebRequestError.ERROR_UNKNOWN_HOST -> "UNKNOWN_HOST"
                    WebRequestError.ERROR_NET_TIMEOUT -> "NET_TIMEOUT"
                    WebRequestError.ERROR_CONNECTION_REFUSED -> "CONNECTION_REFUSED"
                    WebRequestError.ERROR_NET_RESET -> "NET_RESET"
                    WebRequestError.ERROR_NET_INTERRUPT -> "NET_INTERRUPT"
                    WebRequestError.ERROR_MALFORMED_URI -> "MALFORMED_URI"
                    WebRequestError.ERROR_UNKNOWN_PROTOCOL -> "UNSUPPORTED_PROTOCOL"
                    WebRequestError.ERROR_HTTPS_ONLY -> "HTTPS_ONLY"
                    WebRequestError.ERROR_BAD_HSTS_CERT -> "BAD_HSTS_CERT"
                    WebRequestError.ERROR_SECURITY_SSL -> "SECURITY_SSL"
                    WebRequestError.ERROR_SECURITY_BAD_CERT -> "SECURITY_BAD_CERT"
                    WebRequestError.ERROR_REDIRECT_LOOP -> "REDIRECT_LOOP"
                    WebRequestError.ERROR_UNKNOWN_PROXY_HOST -> "UNKNOWN_PROXY_HOST"
                    WebRequestError.ERROR_PROXY_CONNECTION_REFUSED -> "PROXY_CONNECTION_REFUSED"
                    WebRequestError.ERROR_CONTENT_CRASHED -> "CONTENT_CRASHED"
                    WebRequestError.ERROR_SAFEBROWSING_MALWARE_URI,
                    WebRequestError.ERROR_SAFEBROWSING_PHISHING_URI,
                    WebRequestError.ERROR_SAFEBROWSING_UNWANTED_URI,
                    WebRequestError.ERROR_SAFEBROWSING_HARMFUL_URI -> "SAFEBROWSING"
                    else -> "UNKNOWN"
                }
                val categoryName = when (error.category) {
                    WebRequestError.ERROR_CATEGORY_SECURITY -> "SECURITY"
                    WebRequestError.ERROR_CATEGORY_NETWORK -> "NETWORK"
                    WebRequestError.ERROR_CATEGORY_CONTENT -> "CONTENT"
                    WebRequestError.ERROR_CATEGORY_URI -> "URI"
                    WebRequestError.ERROR_CATEGORY_PROXY -> "PROXY"
                    WebRequestError.ERROR_CATEGORY_SAFEBROWSING -> "SAFEBROWSING"
                    else -> "UNKNOWN"
                }
                invokeFlutter(
                    "onWebResourceError",
                    mapOf(
                        "uri" to (uri ?: ""),
                        "code" to error.code,
                        "errorKey" to errorKey,
                        "categoryName" to categoryName
                    )
                )
                return null
            }
        }

        session.progressDelegate = object : GeckoSession.ProgressDelegate {
            override fun onPageStart(s: GeckoSession, url: String) {
                if (!isDisplayableLocation(url)) return
                currentPageUrl = url
                requestedUrl = url
                loadInProgress = true
                loadFailed = false
                committedOk = false
                pageScrollY = 0
                lastCompositorScrollY = 0f
                scrollDragAccumPx = 0f
                setChromeVisible(true)
                invokeFlutter("onPageStart", mapOf("url" to url))
            }

            override fun onPageStop(s: GeckoSession, success: Boolean) {
                loadInProgress = false
                if (success) {
                    loadFailed = false
                    committedOk = true
                }
                finishPullToRefresh()
                restoreInsecureSetting()
                invokeFlutter("onPageStop", mapOf("success" to success))
            }

            override fun onProgressChange(s: GeckoSession, progress: Int) {
                invokeFlutter("onProgressChange", mapOf("progress" to progress))
            }
        }

        session.contentDelegate = object : GeckoSession.ContentDelegate {
            override fun onTitleChange(s: GeckoSession, title: String?) {
                currentTitle = title ?: ""
                invokeFlutter("onTitleChange", mapOf("title" to currentTitle))
            }

            override fun onFullScreen(s: GeckoSession, fullScreen: Boolean) {
                android.util.Log.d("NavPerf", "GeckoSession.onFullScreen fullScreen=$fullScreen pip=${BrowserMediaCoordinator.isInPipMode}")
                isContentFullScreen = fullScreen
                BrowserMediaCoordinator.setFullscreen(s, fullScreen)
                if (fullScreen) finishPullToRefresh()
                updateChromeTranslation(isChromeVisible, animate = false)
                // Fullscreen pages must use the whole surface, not the area
                // reserved for the app chrome.
                applyDynamicToolbarMetrics()
                invokeFlutter("onFullScreen", mapOf("fullScreen" to fullScreen))
            }

            override fun onKill(s: GeckoSession) {
                android.util.Log.w("NavPerf", "GeckoSession killed (tabActive=$isTabActive appForeground=$isAppForeground)")
                needsSessionRecovery = true
                // A killed session is closed; it must be reopened, not reloaded.
                if (isTabActive && isAppForeground) applyActiveState()
            }

            override fun onCrash(s: GeckoSession) {
                android.util.Log.w("NavPerf", "GeckoSession crashed (tabActive=$isTabActive appForeground=$isAppForeground)")
                needsSessionRecovery = true
                if (isTabActive && isAppForeground) applyActiveState()
            }

            override fun onPaintStatusReset(s: GeckoSession) {
                android.util.Log.w("NavPerf", "Paint status reset (page may be blank until next paint)")
            }

            override fun onContextMenu(
                s: GeckoSession,
                screenX: Int,
                screenY: Int,
                element: GeckoSession.ContentDelegate.ContextElement
            ) {
                val hasLink = !element.linkUri.isNullOrEmpty()
                val hasSrc = !element.srcUri.isNullOrEmpty()
                if (!hasLink && !hasSrc) return
                val mediaType = when (element.type) {
                    GeckoSession.ContentDelegate.ContextElement.TYPE_IMAGE -> "image"
                    GeckoSession.ContentDelegate.ContextElement.TYPE_VIDEO -> "video"
                    GeckoSession.ContentDelegate.ContextElement.TYPE_AUDIO -> "audio"
                    else -> "none"
                }
                geckoView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                invokeFlutter(
                    "onContextMenu",
                    mapOf(
                        "baseUri" to (element.baseUri ?: ""),
                        "linkUri" to (element.linkUri ?: ""),
                        "srcUri" to (element.srcUri ?: ""),
                        "title" to (element.title ?: ""),
                        "altText" to (element.altText ?: ""),
                        "textContent" to (element.textContent ?: ""),
                        "type" to mediaType
                    )
                )
            }

            override fun onExternalResponse(s: GeckoSession, response: WebResponse) {
                val url = response.uri
                val direct = response.body != null && WebResponseDownloader.shouldStreamDirectly(url)
                if (direct) {
                    WebResponseDownloader.streamToDownloads(geckoContext, response)
                    return
                }
                var contentType = ""
                var contentDisposition = ""
                for ((k, v) in response.headers) {
                    if (k.equals("content-type", ignoreCase = true)) contentType = v.lowercase()
                    else if (k.equals("content-disposition", ignoreCase = true)) contentDisposition = v.lowercase()
                }
                try { response.body?.close() } catch (_: Exception) {}
                val lower = url.lowercase()
                val isAttachment = contentDisposition.contains("attachment")
                val isInlineMedia = isMediaStream(lower) || contentType.startsWith("audio/") || contentType.startsWith("video/")
                if (isAttachment) {
                    invokeFlutter("onDownloadPrompt", mapOf("url" to url))
                } else if (isInlineMedia) {
                    if (!isSearchOrUiMedia(url, currentPageUrl)) {
                        val type = if (contentType.startsWith("audio/")) "audio" else getMediaType(lower)
                        invokeFlutter("onMediaDetected", mapOf("url" to url, "title" to currentTitle.ifEmpty { "Media Stream" }, "type" to type))
                    }
                } else {
                    invokeFlutter("onDownloadPrompt", mapOf("url" to url))
                }
            }
        }
    }

    /** Reopens a session whose content process was killed or crashed. */
    private fun ensureSessionOpen(): Boolean {
        if (session.isOpen) return true
        val rt = runtime ?: return false
        return try {
            applyDesktopModeSettings()
            session.open(rt)
            ExtensionManager.attachSession(session)
            android.util.Log.d("NavPerf", "Session reopened after kill/crash")
            true
        } catch (t: Throwable) {
            android.util.Log.e("NavPerf", "Session reopen failed", t)
            false
        }
    }

    private fun recoverSession() {
        if (!ensureSessionOpen()) return
        val url = requestedUrl.ifEmpty { currentPageUrl }
        android.util.Log.i("NavPerf", "Recovering session at $url")
        if (url.isNotEmpty()) {
            loadFailed = false
            committedOk = false
            loadInProgress = true
            session.loadUri(url)
        } else {
            session.reload()
        }
    }

    /**
     * Applies the effective visibility (selected tab AND foreground app) to the
     * Gecko session. Called for tab changes, app lifecycle changes and recovery.
     */
    private fun applyActiveState() {
        val effectiveActive = isTabActive && isAppForeground
        val wasEffectiveActive = lastEffectiveActive
        lastEffectiveActive = effectiveActive
        applyMediaPreferences()
        android.util.Log.d("NavPerf", "applyActiveState tabActive=$isTabActive appForeground=$isAppForeground effective=$effectiveActive")
        if (effectiveActive) {
            setContentVisible(true)
            if (needsSessionRecovery) {
                needsSessionRecovery = false
                recoverSession()
            }
            if (!session.isOpen) {
                android.util.Log.w("NavPerf", "Session is not open; skipping activation")
                return
            }
            val needsAttach = geckoView.session !== session
            if (needsAttach) {
                geckoView.setSession(session)
                wrapPrivateAutofillDelegate()
                attachBackgroundSurfaceGuard()
            }
            if (!BrowserMediaCoordinator.isInPipMode && keptActiveAcrossPause && !surfaceDestroyedSinceResume) {
                keptActiveAcrossPause = false
                session.setActive(false)
            }
            session.setActive(true)
            session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
            // Repaint only when the view is actually becoming visible or was
            // reattached. Doing this for every tab on app resume causes a
            // burst of layout + surface transactions and visible jank.
            if (!wasEffectiveActive || needsAttach) {
                geckoView.invalidate()
                geckoView.requestLayout()
            }
        } else {
            if (session.isOpen && (wasEffectiveActive || isAppForeground)) {
                session.setActive(false)
                session.setPriorityHint(GeckoSession.PRIORITY_DEFAULT)
            }
            // Only detach the session when the tab itself is not visible. On app
            // backgrounding the view must stay attached so resume can repaint it.
            if (!isTabActive) {
                // Hide before releasing so the last frame is never left on
                // screen as a standalone surface.
                setContentVisible(false)
                if (session.isOpen && geckoView.session === session) {
                    geckoView.releaseSession()
                }
            }
        }
    }

    fun applyMediaPreferences() {
        val allowBackgroundMedia = BrowserBehaviorStore.backgroundPlayEnabled &&
            (isTabActive || BrowserMediaCoordinator.shouldKeepSessionAliveOnPause(session))
        val suspend = !(allowBackgroundMedia ||
            BrowserMediaCoordinator.isInPipMode ||
            BrowserMediaCoordinator.canEnterPip())
        if (session.settings.suspendMediaWhenInactive != suspend) {
            session.settings.suspendMediaWhenInactive = suspend
        }
    }

    fun onPipModeChanged(inPip: Boolean) {
        applyMediaPreferences()
        pullToRefresh.isEnabled = !inPip
        if (inPip) finishPullToRefresh()
        updateChromeTranslation(isChromeVisible, animate = false)
        if (!session.isOpen) return
        if (inPip && isTabActive) {
            keptActiveAcrossPause = true
            session.setActive(true)
            session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
            geckoView.invalidate()
            geckoView.requestLayout()
        }
    }

    fun onActivityResumed() {
        // MainActivity.onResume can fire for permission dialogs too; only do
        // the full resume recovery on an actual background -> foreground pass.
        if (isAppForeground && !BrowserMediaCoordinator.isInPipMode) return
        if (!isAppForeground) {
            isAppForeground = true
            BrowserMediaCoordinator.setAppForeground(geckoContext, true)
        }
        if (!isTabActive) return
        applyMediaPreferences()
        pullToRefresh.isEnabled = !BrowserMediaCoordinator.isInPipMode
        updateChromeTranslation(isChromeVisible, animate = false)
        // Let Flutter's own resume frame present first, then reattach/repaint
        // Gecko on the next vsync. The old page surface still shows meanwhile.
        lastEffectiveActive = false
        geckoView.postOnAnimation {
            if (isAppForeground && isTabActive) applyActiveState()
        }
    }

    fun onActivityStopped() {
        if (BrowserMediaCoordinator.isInPipMode) return
        if (!isAppForeground) return
        isAppForeground = false
        lastEffectiveActive = false
        if (!isTabActive || !session.isOpen) return
        if (!BrowserMediaCoordinator.shouldKeepSessionAliveOnPause(session)) {
            if (!BrowserBehaviorStore.backgroundPlayEnabled) {
                BrowserMediaCoordinator.dispatchPause()
            }
            if (isContentFullScreen) {
                isContentFullScreen = false
                applyDynamicToolbarMetrics()
                session.exitFullScreen()
            }
            session.setActive(false)
            session.setPriorityHint(GeckoSession.PRIORITY_DEFAULT)
        } else {
            keptActiveAcrossPause = true
            session.setActive(true)
            session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
        }
    }

    override fun getView(): View = rootContainer

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setActive" -> {
                val active = call.argument<Boolean>("active") ?: true
                isTabActive = active
                applyActiveState()
                result.success(true)
            }
            "loadUrl" -> {
                val url = call.argument<String>("url") ?: ""
                restoreInsecureSetting()
                isTabActive = true
                needsSessionRecovery = false
                if (isDisplayableWebUrl(url) || url == "about:blank") requestedUrl = url
                loadFailed = false
                committedOk = false
                loadInProgress = true
                if (!ensureSessionOpen()) {
                    result.error("SESSION_CLOSED", "Unable to reopen GeckoSession", null)
                    return
                }
                attachSessionIfNeeded()
                if (isAppForeground) {
                    session.setActive(true)
                    session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
                }
                session.loadUri(url)
                result.success(true)
            }
            "proceedInsecure" -> {
                val url = call.argument<String>("url") ?: ""
                beginInsecureBypass()
                isTabActive = true
                needsSessionRecovery = false
                if (!ensureSessionOpen()) {
                    result.error("SESSION_CLOSED", "Unable to reopen GeckoSession", null)
                    return
                }
                attachSessionIfNeeded()
                if (isAppForeground) {
                    session.setActive(true)
                    session.setPriorityHint(GeckoSession.PRIORITY_HIGH)
                }
                if (url.isNotEmpty()) {
                    currentPageUrl = url
                    if (isDisplayableWebUrl(url)) requestedUrl = url
                    loadFailed = false
                    committedOk = false
                    loadInProgress = true
                    session.loadUri(url)
                } else {
                    session.reload()
                }
                result.success(true)
            }
            "goBack" -> {
                if (session.isOpen) session.goBack() else { needsSessionRecovery = false; recoverSession() }
                result.success(true)
            }
            "goForward" -> {
                if (session.isOpen) session.goForward() else { needsSessionRecovery = false; recoverSession() }
                result.success(true)
            }
            "reload", "retry" -> {
                retryNavigation()
                result.success(true)
            }
            "stop" -> {
                val wasLoading = loadInProgress
                if (session.isOpen) session.stop()
                loadInProgress = false
                finishPullToRefresh()
                if (wasLoading) invokeFlutter("onPageStop", mapOf("success" to false))
                result.success(true)
            }
            "exitFullScreen" -> {
                isContentFullScreen = false
                finishPullToRefresh()
                updateChromeTranslation(isChromeVisible, animate = false)
                applyDynamicToolbarMetrics()
                if (session.isOpen) session.exitFullScreen()
                result.success(true)
            }
            "setChromeVisible" -> {
                val visible = call.argument<Boolean>("visible") ?: true
                setChromeVisible(visible, notifyFlutter = false)
                result.success(true)
            }
            "setChromeMetrics" -> {
                val insetDp = (call.argument<Number>("bottomInset")?.toFloat() ?: 0f)
                bottomInsetPx = (insetDp * geckoContext.resources.displayMetrics.density + 0.5f).toInt()
                keyboardOpen = call.argument<Boolean>("keyboardOpen") ?: false
                applyDynamicToolbarMetrics()
                result.success(true)
            }
            "setFontSizeFactor" -> {
                val factor = (call.argument<Number>("factor"))?.toFloat() ?: 1.0f
                runtime?.settings?.fontSizeFactor = factor
                result.success(true)
            }
            "setDesktopMode" -> {
                val enabled = call.argument<Boolean>("enabled") ?: false
                isDesktopMode = enabled
                applyDesktopModeSettings()
                if (session.isOpen) {
                    session.reload(GeckoSession.LOAD_FLAGS_BYPASS_CACHE)
                }
                result.success(true)
            }
            "findInPage" -> {
                val text = call.argument<String>("text") ?: ""
                val forward = call.argument<Boolean>("forward") ?: true
                if (session.isOpen) {
                    if (text.isNotEmpty()) {
                        val flags = if (forward) GeckoSession.FINDER_FIND_FORWARD else GeckoSession.FINDER_FIND_BACKWARDS
                        session.finder.find(text, flags).accept { res ->
                            invokeFlutter("onFinderResult", mapOf("current" to (res?.current ?: 0), "total" to (res?.total ?: 0), "searchString" to (res?.searchString ?: "")))
                        }
                    } else {
                        session.finder.clear()
                        invokeFlutter("onFinderResult", mapOf("current" to 0, "total" to 0, "searchString" to ""))
                    }
                }
                result.success(true)
            }
            "clearFindInPage" -> {
                if (session.isOpen) session.finder.clear()
                result.success(true)
            }
            "saveAsPdf" -> {
                if (!session.isOpen) {
                    result.success(null)
                    return
                }
                session.saveAsPdf().accept({ stream ->
                    if (stream == null) {
                        result.success(null)
                        return@accept
                    }
                    CoroutineScope(Dispatchers.Main).launch {
                        val savedName = BrowserPageActionHelper.savePdfToDownloads(geckoContext, stream, currentTitle)
                        result.success(savedName)
                    }
                }, { err ->
                    android.util.Log.e("BrowserPdf", "saveAsPdf failed", err)
                    result.success(null)
                })
            }
            "printPage" -> {
                if (!session.isOpen) {
                    result.success(false)
                    return
                }
                session.didPrintPageContent().accept({ ok ->
                    result.success(ok == true)
                }, { err ->
                    android.util.Log.e("BrowserPrint", "printPage failed", err)
                    result.success(false)
                })
            }
            else -> result.notImplemented()
        }
    }

    override fun dispose() {
        channel.setMethodCallHandler(null)
        restoreInsecureSetting()
        BrowserMediaCoordinator.unregister(this, session)
        geckoView.removeCallbacks(refreshTimeout)
        pullToRefresh.setOnRefreshListener(null)
        try { session.close() } catch (_: Throwable) {}
        try { geckoView.releaseSession() } catch (_: Throwable) {}
    }
}

/**
 * GeckoView that records how APZ handled the current gesture's ACTION_DOWN.
 *
 * Pull-to-refresh must only take over when the scroll container under the
 * finger is already at its top. The root document scroll position is not
 * enough: sites like YouTube and Instagram scroll comments, reels and chat
 * panes inside nested `overflow` containers while the document stays at 0.
 */
private class RefreshAwareGeckoView(context: Context) : GeckoView(context) {

    /**
     * APZ's answer for the current gesture. `null` means it has not arrived
     * yet; refreshing is allowed during that window, matching Firefox, because
     * [androidx.swiperefreshlayout.widget.SwipeRefreshLayout] only samples
     * this on ACTION_MOVE.
     */
    @Volatile
    private var touchResult: PanZoomController.InputResultDetail? = null

    /** Guards against a late APZ callback from a previous gesture. */
    @Volatile
    private var gestureId: Int = 0

    override fun onTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                val currentGesture = ++gestureId
                touchResult = null
                // Do not let SwipeRefreshLayout steal the gesture until APZ
                // says which scroll container the touch landed in.
                parent?.requestDisallowInterceptTouchEvent(true)
                // The DOWN must be dispatched exactly once: route it through
                // the detail API instead of super.onTouchEvent().
                onTouchEventForDetailResult(event).accept { detail ->
                    if (currentGesture != gestureId) return@accept
                    touchResult = detail
                    if (canOverscrollTop()) {
                        parent?.requestDisallowInterceptTouchEvent(false)
                    }
                }
                return true
            }
            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_CANCEL -> {
                gestureId++
                touchResult = null
                parent?.requestDisallowInterceptTouchEvent(false)
            }
        }
        return super.onTouchEvent(event)
    }

    /**
     * True when the touched scroll container is at its top, permits vertical
     * overscroll and did not consume the touch itself. Mirrors Firefox's
     * `InputResultDetail.canOverscrollTop()`.
     */
    fun canOverscrollTop(): Boolean {
        val detail = touchResult ?: return true
        return detail.handledResult() != PanZoomController.INPUT_RESULT_HANDLED_CONTENT &&
            (detail.scrollableDirections() and PanZoomController.SCROLLABLE_FLAG_TOP) == 0 &&
            (detail.overscrollDirections() and PanZoomController.OVERSCROLL_FLAG_VERTICAL) != 0
    }

    fun isContentHandlingTouch(): Boolean =
        touchResult?.handledResult() == PanZoomController.INPUT_RESULT_HANDLED_CONTENT

    fun canScrollVerticallyInGesture(): Boolean {
        val detail = touchResult ?: return false
        val verticalFlags = PanZoomController.SCROLLABLE_FLAG_TOP or PanZoomController.SCROLLABLE_FLAG_BOTTOM
        return (detail.scrollableDirections() and verticalFlags) != 0
    }
}
