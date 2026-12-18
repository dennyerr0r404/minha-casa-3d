package __PKG__

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.google.ar.core.Anchor
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Frame
import com.google.ar.core.Plane
import com.google.ar.core.Point
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import com.google.ar.core.exceptions.CameraNotAvailableException
import com.google.ar.core.exceptions.UnavailableDeviceNotCompatibleException
import com.google.ar.core.exceptions.UnavailableException
import com.google.ar.core.exceptions.UnavailableUserDeclinedInstallationException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.Locale
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.sqrt

/**
 * Medir o cômodo com a câmera (ARCore): mire nos cantos do chão e toque em
 * "Marcar canto"; o pé-direito sai mirando no teto acima do canto 1.
 * Devolve os cantos (x, z em metros) para o app criar o cômodo.
 */
class ArMeasureActivity : Activity(), GLSurfaceView.Renderer {

    companion object {
        const val EXTRA_CORNERS = "corners"
        const val EXTRA_CEILING = "ceiling"
        const val EXTRA_ERROR = "error"
        private const val REQUEST_CAMERA = 77
    }

    private var session: Session? = null
    private var installRequested = false
    private lateinit var glView: GLSurfaceView
    private lateinit var overlay: OverlayView
    private lateinit var status: TextView
    private lateinit var markButton: Button
    private lateinit var heightButton: Button
    private val background = CameraBackground()

    // Só mexidos na linha do OpenGL.
    private val anchors = mutableListOf<Anchor>()
    private var floorY = 0f
    private var viewW = 1
    private var viewH = 1

    // Pedidos da tela para a linha do OpenGL.
    @Volatile private var wantMark = false
    @Volatile private var wantUndo = false
    @Volatile private var heightMode = false
    @Volatile private var ceiling = -1f

    /** Cópia do que o desenho por cima precisa (trocada a cada quadro). */
    class Snapshot(
        val viewProj: FloatArray,
        val width: Int,
        val height: Int,
        val corners: List<FloatArray>,
        val reticle: FloatArray?,
        val tracking: Boolean,
        val hasPlane: Boolean,
        val heightMode: Boolean,
        val ceiling: Float,
        val ceilingTop: FloatArray?,
    )

    @Volatile private var snapshot: Snapshot? = null

    private fun dp(v: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        glView = GLSurfaceView(this).apply {
            preserveEGLContextOnPause = true
            setEGLContextClientVersion(2)
            setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            setRenderer(this@ArMeasureActivity)
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        overlay = OverlayView(this)

        status = TextView(this).apply {
            setTextColor(Color.WHITE)
            textSize = 15f
            setBackgroundColor(Color.argb(170, 16, 20, 19))
            val p = dp(12f).toInt()
            setPadding(p, p, p, p)
            text = "Aponte para o chão e mova o celular devagar."
        }

        fun button(label: String, primary: Boolean, onClick: () -> Unit) = Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 14f
            setTextColor(if (primary) Color.WHITE else Color.rgb(23, 32, 28))
            setBackgroundColor(if (primary) Color.rgb(31, 138, 91) else Color.rgb(236, 240, 236))
            setOnClickListener { onClick() }
        }

        markButton = button("Marcar canto", true) { wantMark = true }
        val undo = button("Desfazer", false) { wantUndo = true }
        heightButton = button("Pé-direito", false) {
            heightMode = !heightMode
            refreshButtons()
        }
        val done = button("Concluir", false) { finishWithResult() }

        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            val m = dp(4f).toInt()
            for (b in listOf(undo, heightButton, markButton, done)) {
                val lp = LinearLayout.LayoutParams(0, dp(52f).toInt(), if (b == markButton) 1.4f else 1f)
                lp.setMargins(m, m, m, m)
                addView(b, lp)
            }
        }
        val bottom = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.argb(200, 16, 20, 19))
            val p = dp(8f).toInt()
            setPadding(p, p, p, p + dp(16f).toInt())
            addView(row)
        }

        val root = FrameLayout(this)
        root.addView(glView, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(overlay, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.addView(status, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP))
        root.addView(bottom, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))
        setContentView(root)
        refreshButtons()
    }

    private fun refreshButtons() {
        markButton.text = if (heightMode) "Marcar teto" else "Marcar canto"
        heightButton.text = if (heightMode) "Voltar" else "Pé-direito"
    }

    private fun fail(message: String) {
        setResult(RESULT_CANCELED, Intent().putExtra(EXTRA_ERROR, message))
        finish()
    }

    override fun onResume() {
        super.onResume()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA)
            return
        }
        if (session == null) {
            try {
                when (ArCoreApk.getInstance().requestInstall(this, !installRequested)) {
                    ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                        installRequested = true
                        return
                    }
                    else -> {}
                }
                val s = Session(this)
                val config = Config(s)
                config.planeFindingMode = Config.PlaneFindingMode.HORIZONTAL
                config.updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                config.focusMode = Config.FocusMode.AUTO
                if (s.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                    config.depthMode = Config.DepthMode.AUTOMATIC
                }
                s.configure(config)
                session = s
            } catch (e: UnavailableUserDeclinedInstallationException) {
                fail("Para medir com a câmera é preciso instalar o \"Google Play Services para RA\".")
                return
            } catch (e: UnavailableDeviceNotCompatibleException) {
                fail("Este celular não é compatível com a realidade aumentada do Google (ARCore).")
                return
            } catch (e: UnavailableException) {
                fail("A realidade aumentada não está disponível: ${e.javaClass.simpleName}.")
                return
            } catch (e: Exception) {
                fail("Não deu para abrir a câmera em RA: ${e.message ?: e.javaClass.simpleName}.")
                return
            }
        }
        try {
            session?.resume()
        } catch (e: CameraNotAvailableException) {
            fail("A câmera está sendo usada por outro app. Feche-o e tente de novo.")
            return
        }
        glView.onResume()
    }

    override fun onPause() {
        super.onPause()
        if (session != null) {
            glView.onPause()
            session?.pause()
        }
    }

    override fun onDestroy() {
        session?.close()
        session = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_CAMERA &&
            (grantResults.isEmpty() || grantResults[0] != PackageManager.PERMISSION_GRANTED)) {
            fail("Sem permissão da câmera não dá para medir em RA.")
        }
    }

    @Deprecated("Voltar cancela a medição.")
    override fun onBackPressed() {
        setResult(RESULT_CANCELED)
        super.onBackPressed()
    }

    private fun finishWithResult() {
        val snap = snapshot
        val corners = snap?.corners ?: emptyList()
        if (corners.size < 3) {
            Toast.makeText(this, "Marque pelo menos 3 cantos do chão.", Toast.LENGTH_LONG).show()
            return
        }
        val out = FloatArray(corners.size * 2)
        for (i in corners.indices) {
            out[2 * i] = corners[i][0]
            out[2 * i + 1] = corners[i][2]
        }
        val data = Intent().putExtra(EXTRA_CORNERS, out)
        if (ceiling > 0f) data.putExtra(EXTRA_CEILING, ceiling)
        setResult(RESULT_OK, data)
        finish()
    }

    // ---------- OpenGL ----------

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES20.glClearColor(0f, 0f, 0f, 1f)
        background.create()
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES20.glViewport(0, 0, width, height)
        viewW = width
        viewH = height
        @Suppress("DEPRECATION")
        val rotation = windowManager.defaultDisplay.rotation
        session?.setDisplayGeometry(rotation, width, height)
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        val frame: Frame
        try {
            s.setCameraTextureName(background.textureId)
            frame = s.update()
        } catch (e: Exception) {
            return
        }
        background.draw(frame)
        val camera = frame.camera
        val tracking = camera.trackingState == TrackingState.TRACKING

        if (wantUndo) {
            wantUndo = false
            if (anchors.isNotEmpty()) anchors.removeAt(anchors.size - 1).detach()
            if (anchors.isEmpty()) ceiling = -1f
        }

        val proj = FloatArray(16)
        val view = FloatArray(16)
        val vp = FloatArray(16)
        camera.getProjectionMatrix(proj, 0, 0.05f, 100f)
        camera.getViewMatrix(view, 0)
        Matrix.multiplyMM(vp, 0, proj, 0, view, 0)

        // Mira no centro da tela: procura o chão (plano ou ponto de
        // profundidade) sob a mira.
        var reticle: FloatArray? = null
        var hitAnchorFactory: com.google.ar.core.HitResult? = null
        if (tracking && !heightMode) {
            for (hit in frame.hitTest(viewW / 2f, viewH / 2f)) {
                val t = hit.trackable
                val ok = when (t) {
                    is Plane -> t.type == Plane.Type.HORIZONTAL_UPWARD_FACING &&
                        t.isPoseInPolygon(hit.hitPose)
                    is Point -> t.orientationMode == Point.OrientationMode.ESTIMATED_SURFACE_NORMAL
                    else -> t.javaClass.simpleName == "DepthPoint"
                }
                if (ok) {
                    reticle = floatArrayOf(hit.hitPose.tx(), hit.hitPose.ty(), hit.hitPose.tz())
                    hitAnchorFactory = hit
                    break
                }
            }
        }

        // Pé-direito: o raio do centro da tela contra a linha em pé que sai
        // do canto 1.
        var ceilingTop: FloatArray? = null
        if (tracking && heightMode && anchors.isNotEmpty()) {
            val c = anchors[0].pose
            val pose = camera.displayOrientedPose
            val z = pose.zAxis
            val dx = -z[0]
            val dy = -z[1]
            val dz = -z[2]
            val ox = pose.tx()
            val oy = pose.ty()
            val oz = pose.tz()
            val hh = dx * dx + dz * dz
            if (hh > 1e-6f) {
                val t = ((c.tx() - ox) * dx + (c.tz() - oz) * dz) / hh
                if (t > 0f) {
                    val y = oy + dy * t
                    ceilingTop = floatArrayOf(c.tx(), y, c.tz())
                }
            }
        }

        if (wantMark) {
            wantMark = false
            if (heightMode) {
                val top = ceilingTop
                if (top != null && anchors.isNotEmpty()) {
                    val h = top[1] - anchors[0].pose.ty()
                    if (h > 1.5f && h < 8f) {
                        ceiling = h
                        heightMode = false
                        runOnUiThread { refreshButtons() }
                    } else {
                        toast("Mire no canto do teto bem acima do canto 1.")
                    }
                }
            } else {
                val hit = hitAnchorFactory
                if (hit != null) {
                    try {
                        val a = hit.createAnchor()
                        if (anchors.isEmpty()) floorY = a.pose.ty()
                        anchors.add(a)
                    } catch (e: Exception) {
                        toast("Não deu para marcar aqui. Tente de novo.")
                    }
                } else {
                    toast("Aponte para o chão até o círculo ficar verde.")
                }
            }
        }

        val corners = anchors.map { floatArrayOf(it.pose.tx(), it.pose.ty(), it.pose.tz()) }
        val hasPlane = s.getAllTrackables(Plane::class.java).any {
            it.trackingState == TrackingState.TRACKING && it.type == Plane.Type.HORIZONTAL_UPWARD_FACING
        }
        snapshot = Snapshot(
            vp, viewW, viewH, corners, reticle, tracking, hasPlane,
            heightMode, ceiling, ceilingTop,
        )
        overlay.postInvalidate()
        val msg = statusText(tracking, hasPlane, corners.size, reticle != null)
        runOnUiThread { if (status.text != msg) status.text = msg }
    }

    private fun toast(msg: String) = runOnUiThread {
        Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
    }

    private fun statusText(tracking: Boolean, plane: Boolean, n: Int, hit: Boolean): String {
        if (!tracking) return "Mova o celular devagar para a câmera se localizar."
        if (heightMode) return "Mire no canto do TETO bem acima do canto 1 e toque em Marcar teto."
        if (!plane) return "Aponte para o chão e mova o celular devagar até achar o piso."
        val base = when {
            n == 0 -> "Mire no primeiro canto do chão e toque em Marcar canto."
            n < 3 -> "Canto $n marcado. Mire no próximo canto, dando a volta no cômodo."
            else -> "$n cantos. Marque os outros ou toque em Concluir."
        }
        return if (hit) base else "$base (círculo vermelho: chão não encontrado ali)"
    }

    // ---------- Desenho por cima (Canvas) ----------

    inner class OverlayView(ctx: Context) : View(ctx) {
        private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(46, 204, 113)
            strokeWidth = dp(3f)
            style = Paint.Style.STROKE
        }
        private val live = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            strokeWidth = dp(2f)
            style = Paint.Style.STROKE
        }
        private val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.rgb(46, 204, 113) }
        private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dp(3f)
        }
        private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = dp(14f)
            textAlign = Paint.Align.CENTER
            isFakeBoldText = true
        }
        private val label = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(190, 16, 20, 19) }

        private fun project(vp: FloatArray, p: FloatArray, w: Int, h: Int): FloatArray? {
            val v = FloatArray(4)
            Matrix.multiplyMV(v, 0, vp, 0, floatArrayOf(p[0], p[1], p[2], 1f), 0)
            if (v[3] <= 0.01f) return null
            val x = (v[0] / v[3] + 1f) / 2f * w
            val y = (1f - v[1] / v[3]) / 2f * h
            return floatArrayOf(x * width / w.coerceAtLeast(1), y * height / h.coerceAtLeast(1))
        }

        private fun dist(a: FloatArray, b: FloatArray): Float {
            val dx = a[0] - b[0]
            val dz = a[2] - b[2]
            return sqrt(dx * dx + dz * dz)
        }

        private fun meters(v: Float) = String.format(Locale("pt", "BR"), "%.2f m", v)

        private fun tag(canvas: Canvas, x: Float, y: Float, s: String) {
            val w = text.measureText(s) / 2 + dp(6f)
            canvas.drawRoundRect(RectF(x - w, y - dp(18f), x + w, y + dp(6f)), dp(6f), dp(6f), label)
            canvas.drawText(s, x, y, text)
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val s = snapshot ?: return
            val pts = s.corners.map { project(s.viewProj, it, s.width, s.height) }
            // Paredes marcadas e a medida de cada uma.
            for (i in 1 until pts.size) {
                val a = pts[i - 1]
                val b = pts[i]
                if (a != null && b != null) {
                    canvas.drawLine(a[0], a[1], b[0], b[1], line)
                    tag(canvas, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2,
                        meters(dist(s.corners[i - 1], s.corners[i])))
                }
            }
            // Fechamento (último → primeiro), mais fraco.
            if (pts.size >= 3) {
                val a = pts.last()
                val b = pts.first()
                if (a != null && b != null) {
                    live.alpha = 140
                    canvas.drawLine(a[0], a[1], b[0], b[1], live)
                    live.alpha = 255
                    tag(canvas, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2,
                        meters(dist(s.corners.last(), s.corners.first())))
                }
            }
            // Linha viva do último canto até a mira.
            val r = s.reticle
            if (r != null && s.corners.isNotEmpty()) {
                val a = pts.last()
                val b = project(s.viewProj, r, s.width, s.height)
                if (a != null && b != null) {
                    canvas.drawLine(a[0], a[1], b[0], b[1], live)
                    tag(canvas, b[0], b[1] - dp(26f), meters(dist(s.corners.last(), r)))
                }
            }
            for ((i, p) in pts.withIndex()) {
                if (p == null) continue
                canvas.drawCircle(p[0], p[1], dp(9f), dot)
                canvas.drawText("${i + 1}", p[0], p[1] + dp(5f), text)
            }
            // Pé-direito: linha em pé no canto 1.
            val top = s.ceilingTop
            if (s.heightMode && top != null && s.corners.isNotEmpty()) {
                val a = pts.first()
                val b = project(s.viewProj, top, s.width, s.height)
                if (a != null && b != null) {
                    canvas.drawLine(a[0], a[1], b[0], b[1], live)
                    tag(canvas, b[0], b[1] - dp(10f), meters(top[1] - s.corners[0][1]))
                }
            }
            if (s.ceiling > 0f) {
                tag(canvas, width / 2f, dp(90f), "Pé-direito ${meters(s.ceiling)}")
            }
            // Mira.
            val cx = width / 2f
            val cy = height / 2f
            ring.color = if (s.heightMode || s.reticle != null) Color.rgb(46, 204, 113) else Color.rgb(231, 76, 60)
            canvas.drawCircle(cx, cy, dp(16f), ring)
            canvas.drawCircle(cx, cy, dp(2.5f), ring)
        }
    }
}

/** Desenha a imagem da câmera no fundo (textura externa do ARCore). */
class CameraBackground {
    var textureId = -1
        private set
    private var program = 0
    private var posAttr = 0
    private var texAttr = 0
    private val quad: FloatBuffer = floatBuffer(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
    private val uv: FloatBuffer = floatBuffer(FloatArray(8))

    private fun floatBuffer(a: FloatArray): FloatBuffer {
        val b = ByteBuffer.allocateDirect(a.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
        b.put(a)
        b.position(0)
        return b
    }

    private fun shader(type: Int, src: String): Int {
        val s = GLES20.glCreateShader(type)
        GLES20.glShaderSource(s, src)
        GLES20.glCompileShader(s)
        return s
    }

    fun create() {
        val ids = IntArray(1)
        GLES20.glGenTextures(1, ids, 0)
        textureId = ids[0]
        val target = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
        GLES20.glBindTexture(target, textureId)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)

        val vs = shader(GLES20.GL_VERTEX_SHADER, """
            attribute vec4 a_Position;
            attribute vec2 a_TexCoord;
            varying vec2 v_TexCoord;
            void main() {
              gl_Position = a_Position;
              v_TexCoord = a_TexCoord;
            }
        """.trimIndent())
        val fs = shader(GLES20.GL_FRAGMENT_SHADER, """
            #extension GL_OES_EGL_image_external : require
            precision mediump float;
            varying vec2 v_TexCoord;
            uniform samplerExternalOES sTexture;
            void main() {
              gl_FragColor = texture2D(sTexture, v_TexCoord);
            }
        """.trimIndent())
        program = GLES20.glCreateProgram()
        GLES20.glAttachShader(program, vs)
        GLES20.glAttachShader(program, fs)
        GLES20.glLinkProgram(program)
        posAttr = GLES20.glGetAttribLocation(program, "a_Position")
        texAttr = GLES20.glGetAttribLocation(program, "a_TexCoord")
    }

    fun draw(frame: Frame) {
        if (frame.hasDisplayGeometryChanged()) {
            quad.position(0)
            uv.position(0)
            frame.transformCoordinates2d(
                Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES, quad,
                Coordinates2d.TEXTURE_NORMALIZED, uv
            )
            quad.position(0)
            uv.position(0)
        }
        if (frame.timestamp == 0L) return
        GLES20.glDisable(GLES20.GL_DEPTH_TEST)
        GLES20.glDepthMask(false)
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        GLES20.glUseProgram(program)
        GLES20.glVertexAttribPointer(posAttr, 2, GLES20.GL_FLOAT, false, 0, quad)
        GLES20.glVertexAttribPointer(texAttr, 2, GLES20.GL_FLOAT, false, 0, uv)
        GLES20.glEnableVertexAttribArray(posAttr)
        GLES20.glEnableVertexAttribArray(texAttr)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(posAttr)
        GLES20.glDisableVertexAttribArray(texAttr)
        GLES20.glDepthMask(true)
        GLES20.glEnable(GLES20.GL_DEPTH_TEST)
    }
}
