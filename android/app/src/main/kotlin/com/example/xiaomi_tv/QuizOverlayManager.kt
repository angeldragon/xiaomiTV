package com.example.xiaomi_tv

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.TextView

/**
 * 系统级答题弹窗：以 TYPE_APPLICATION_OVERLAY 覆盖在任意应用上方。
 *
 * 规则与 Flutter 版一致：第 n 次弹 n+2 道题，全部答对才关闭；返回键被屏蔽，
 * 遥控器方向键选择选项，确定键选中。
 */
class QuizOverlayManager(
    private val context: Context,
    private val onPassed: () -> Unit,
) {
    private val windowManager = context.getSystemService(WindowManager::class.java)
    private val handler = Handler(Looper.getMainLooper())

    companion object {
        private const val TAG = "QuizOverlayManager"
    }

    var isShowing = false
        private set

    private var root: FrameLayout? = null
    private var errorView: TextView? = null
    private var bank: List<QuestionBank.Question> = emptyList()
    private var attempt = 1
    private var questions: List<QuestionBank.Question> = emptyList()
    private var groups: List<RadioGroup> = emptyList()
    private val progress = context.getSharedPreferences("quiz_progress", Context.MODE_PRIVATE)

    /** 服务启动时把题库预读进内存，弹题时即可同步显示。 */
    fun preload() {
        Thread {
            val loaded = QuestionBank.load(context)
            handler.post {
                if (loaded.isNotEmpty()) {
                    bank = loaded
                    Log.i(TAG, "question bank preloaded: ${bank.size} questions")
                } else {
                    Log.w(TAG, "question bank preload returned empty")
                }
            }
        }.start()
    }

    /** 触发一次新的防沉迷弹题（从第 1 次、3 道题开始）。 */
    fun showNext() {
        if (isShowing) return
        attempt = progress.getInt("attempt", 1).coerceAtLeast(1)
        // Bundled assets are small and local: ensure window creation is synchronous.
        if (bank.isEmpty()) bank = QuestionBank.loadBundled(context)
        if (bank.isNotEmpty()) {
            // 同步显示：厂商可能在异步加载期间冻结后台进程，导致弹窗永远出不来。
            regenerate(null)
            Log.i(TAG, "quiz overlay shown synchronously, questions=${questions.size}")
            return
        }
        Log.e(TAG, "question bank empty, quiz not shown")
    }

    /** 仅供调试：模拟本轮未全对，强制进入下一轮（题数 +1）。 */
    fun debugFailCurrentAttempt() {
        if (!isShowing) return
        attempt += 1
        regenerate("第 ${attempt - 1} 次没有全部答对，再答 ${attempt + 2} 道题，全对才能继续观看。")
    }

    fun debugAnswer(correct: Boolean) {
        if (!isShowing) return
        groups.forEachIndexed { index, group ->
            val q = questions[index]
            val answer = if (correct || index > 0) q.answerIndex else (q.answerIndex + 1) % q.options.size
            group.check(group.getChildAt(answer).id)
        }
        submit()
    }

    fun debugState(): String = "showing=$isShowing,attempt=$attempt,count=${questions.size}"

    fun dismiss() {
        if (isShowing) {
            try {
                root?.let { windowManager.removeView(it) }
            } catch (e: Throwable) {
                Log.w(TAG, "dismiss overlay failed: ${e.message}")
            }
            isShowing = false
        }
        root = null
    }

    fun reset() {
        dismiss()
        progress.edit().clear().apply()
        attempt = 1
    }

    /** 生成 n+2 道题并展示/刷新弹窗。 */
    private fun regenerate(message: String?) {
        progress.edit().putInt("attempt", attempt).apply()
        questions = QuizSelection.pick(bank, attempt + 2) { it.subject }
        val params = (root?.layoutParams as? WindowManager.LayoutParams) ?: WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply { gravity = Gravity.CENTER }

        if (isShowing) {
            try {
                root?.let { windowManager.removeView(it) }
            } catch (e: Throwable) {
                Log.w(TAG, "remove previous overlay failed: ${e.message}")
            }
            isShowing = false
        }
        val view = buildView(message)
        try {
            windowManager.addView(view, params)
            root = view
            isShowing = true
        } catch (e: Throwable) {
            // 电视系统可能在窗口切换时拒绝添加悬浮窗，记录真实状态由看门狗下轮重试。
            Log.e(TAG, "add overlay failed: ${e.message}")
            root = null
            isShowing = false
        }
        // 遥控器默认焦点落在第一题的第一个选项。
        groups.firstOrNull()?.getChildAt(0)?.requestFocus()
    }

    private fun submit() {
        if (groups.any { it.checkedRadioButtonId == -1 }) {
            errorView?.text = "还有题目没有作答，请全部作答后再提交。"
            errorView?.visibility = View.VISIBLE
            return
        }
        val allCorrect = groups.withIndex().all { (i, g) ->
            val checked = g.findViewById<RadioButton>(g.checkedRadioButtonId)
            (checked?.tag as? Int) == questions[i].answerIndex
        }
        if (allCorrect) {
            reset()
            onPassed()
        } else {
            attempt += 1
            regenerate("第 ${attempt - 1} 次没有全部答对，再答 ${attempt + 2} 道题，全对才能继续观看。")
        }
    }

    private fun buildView(message: String?): FrameLayout {
        // 自定义根 View 拦截返回键：遥控器按返回也不能绕过答题。
        val frame = object : FrameLayout(context) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK) return true
                return super.dispatchKeyEvent(event)
            }
        }
        frame.setBackgroundColor(0xE6000000.toInt())
        frame.isFocusableInTouchMode = true

        val card = LinearLayout(context)
        card.orientation = LinearLayout.VERTICAL
        card.background = GradientDrawable().apply {
            setColor(Color.WHITE)
            cornerRadius = dp(12).toFloat()
        }
        val cardParams = FrameLayout.LayoutParams(
            dp(620),
            (context.resources.displayMetrics.heightPixels * 0.85f).toInt(),
        ).apply { gravity = Gravity.CENTER }

        val title = TextView(context).apply {
            text = "休息一下吧，答对 ${attempt + 2} 道题才能继续观看（第 $attempt 次）"
            setBackgroundColor(0xFFFF9800.toInt())
            setTextColor(Color.WHITE)
            textSize = 18f
            setPadding(dp(16), dp(12), dp(16), dp(12))
        }
        card.addView(title, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ))

        val scroll = ScrollView(context)
        val content = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(8), dp(20), dp(8))
        }
        val newGroups = mutableListOf<RadioGroup>()
        questions.forEachIndexed { qi, q ->
            val qv = TextView(context).apply {
                text = "${qi + 1}. [${q.subject}] ${q.question}"
                textSize = 17f
                setTextColor(Color.BLACK)
                setPadding(0, dp(14), 0, dp(4))
            }
            content.addView(qv)
            val rg = RadioGroup(context)
            q.options.forEachIndexed { oi, opt ->
                val rb = RadioButton(context).apply {
                    text = opt
                    id = View.generateViewId()
                    tag = oi
                    textSize = 16f
                }
                rg.addView(rb)
            }
            content.addView(rg)
            newGroups.add(rg)
        }
        groups = newGroups
        scroll.addView(content)
        card.addView(scroll, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f,
        ))

        val err = TextView(context).apply {
            setTextColor(0xFFD32F2F.toInt())
            textSize = 14f
            setPadding(dp(20), dp(4), dp(20), dp(4))
            if (message != null) text = message else visibility = View.GONE
        }
        errorView = err
        card.addView(err)

        val submitBtn = Button(context).apply {
            text = "提交答案"
            textSize = 18f
            setOnClickListener { submit() }
        }
        card.addView(submitBtn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { setMargins(dp(20), dp(8), dp(20), dp(16)) })

        frame.addView(card, cardParams)
        return frame
    }

    private fun dp(v: Int): Int =
        (v * context.resources.displayMetrics.density).toInt()
}
