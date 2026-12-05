package com.dab.browser

import android.app.Activity
import android.app.AlertDialog
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Intent
import android.net.Uri
import android.text.InputType
import android.webkit.MimeTypeMap
import android.widget.EditText
import android.widget.LinearLayout
import org.mozilla.geckoview.AllowOrDeny
import org.mozilla.geckoview.GeckoResult
import org.mozilla.geckoview.GeckoSession
import java.util.Calendar
import java.util.Locale

/**
 * Handles GeckoView web prompts: file uploads, JS alert/confirm/prompt,
 * beforeunload/repost, <select> choice pickers, date/time, color, auth, popup, and share.
 */
class BrowserPromptDelegate(
    private val activity: Activity
) : GeckoSession.PromptDelegate {

    private fun isActivityUsable(): Boolean = !activity.isFinishing && !activity.isDestroyed

    private fun completeDismiss(prompt: GeckoSession.PromptDelegate.BasePrompt): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> =
        GeckoResult.fromValue(prompt.dismiss())

    override fun onAlertPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.AlertPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        AlertDialog.Builder(activity)
            .setTitle(prompt.title?.ifBlank { null } ?: "Alert")
            .setMessage(prompt.message ?: "")
            .setPositiveButton("OK") { _, _ -> result.complete(prompt.dismiss()) }
            .setOnCancelListener { result.complete(prompt.dismiss()) }
            .show()
        return result
    }

    override fun onButtonPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.ButtonPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        AlertDialog.Builder(activity)
            .setTitle(prompt.title?.ifBlank { null } ?: "Confirm")
            .setMessage(prompt.message ?: "")
            .setPositiveButton("OK") { _, _ ->
                result.complete(prompt.confirm(GeckoSession.PromptDelegate.ButtonPrompt.Type.POSITIVE))
            }
            .setNegativeButton("Cancel") { _, _ ->
                result.complete(prompt.confirm(GeckoSession.PromptDelegate.ButtonPrompt.Type.NEGATIVE))
            }
            .setOnCancelListener { result.complete(prompt.dismiss()) }
            .show()
        return result
    }

    override fun onBeforeUnloadPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.BeforeUnloadPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        AlertDialog.Builder(activity)
            .setTitle("Leave site?")
            .setMessage("Changes you made may not be saved.")
            .setPositiveButton("Leave") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.ALLOW)) }
            .setNegativeButton("Stay") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .setOnCancelListener { result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .show()
        return result
    }

    override fun onRepostConfirmPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.RepostConfirmPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        AlertDialog.Builder(activity)
            .setTitle("Confirm form resubmission")
            .setMessage("The page needs to resend information you submitted earlier.")
            .setPositiveButton("Resend") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.ALLOW)) }
            .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .setOnCancelListener { result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .show()
        return result
    }

    override fun onTextPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.TextPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val input = EditText(activity).apply { setText(prompt.defaultValue ?: "") }
        val container = wrapInput(input)
        AlertDialog.Builder(activity)
            .setTitle(prompt.title?.ifBlank { null } ?: "Prompt")
            .setMessage(prompt.message ?: "")
            .setView(container)
            .setPositiveButton("OK") { _, _ -> result.complete(prompt.confirm(input.text.toString())) }
            .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
            .setOnCancelListener { result.complete(prompt.dismiss()) }
            .show()
        return result
    }

    override fun onAuthPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.AuthPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val onlyPassword = (prompt.authOptions.flags and
            GeckoSession.PromptDelegate.AuthPrompt.AuthOptions.Flags.ONLY_PASSWORD) != 0
        val userInput = EditText(activity).apply {
            hint = "Username"
            setText(prompt.authOptions.username ?: "")
        }
        val passInput = EditText(activity).apply {
            hint = "Password"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            setText(prompt.authOptions.password ?: "")
        }
        val layout = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (20 * activity.resources.displayMetrics.density).toInt()
            setPadding(pad, pad / 2, pad, 0)
            if (!onlyPassword) addView(userInput)
            addView(passInput)
        }
        AlertDialog.Builder(activity)
            .setTitle(prompt.title?.ifBlank { null } ?: "Sign in")
            .setMessage(prompt.message ?: "")
            .setView(layout)
            .setPositiveButton("Sign in") { _, _ ->
                val pass = passInput.text.toString()
                if (onlyPassword) {
                    result.complete(prompt.confirm(pass))
                } else {
                    result.complete(prompt.confirm(userInput.text.toString(), pass))
                }
            }
            .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
            .setOnCancelListener { result.complete(prompt.dismiss()) }
            .show()
        return result
    }

    override fun onChoicePrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.ChoicePrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val flat = flattenChoices(prompt.choices)
        if (flat.isEmpty()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val labels = flat.map { it.label ?: "" }.toTypedArray()
        val builder = AlertDialog.Builder(activity)
        if (!prompt.title.isNullOrBlank()) builder.setTitle(prompt.title)

        if (prompt.type == GeckoSession.PromptDelegate.ChoicePrompt.Type.MULTIPLE) {
            val checked = BooleanArray(flat.size) { i -> flat[i].selected }
            builder
                .setMultiChoiceItems(labels, checked) { _, which, isChecked ->
                    if (!flat[which].disabled) checked[which] = isChecked
                }
                .setPositiveButton("OK") { _, _ ->
                    val chosen = flat.filterIndexed { i, c -> checked[i] && !c.disabled }.toTypedArray()
                    result.complete(prompt.confirm(chosen))
                }
                .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
        } else {
            val preselected = flat.indexOfFirst { it.selected }
            builder
                .setSingleChoiceItems(labels, preselected) { dialog, which ->
                    val choice = flat[which]
                    if (!choice.disabled) {
                        dialog.dismiss()
                        result.complete(prompt.confirm(choice))
                    }
                }
                .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
        }
        builder.setOnCancelListener { result.complete(prompt.dismiss()) }.show()
        return result
    }

    override fun onDateTimePrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.DateTimePrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val cal = Calendar.getInstance()
        val def = prompt.defaultValue ?: ""
        parseDateParts(def, cal)

        when (prompt.type) {
            GeckoSession.PromptDelegate.DateTimePrompt.Type.TIME -> {
                parseTimeParts(def, cal)
                val dlg = TimePickerDialog(activity, { _, h, m ->
                    result.complete(prompt.confirm(String.format(Locale.US, "%02d:%02d", h, m)))
                }, cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE), false)
                dlg.setOnCancelListener { result.complete(prompt.dismiss()) }
                dlg.show()
            }
            GeckoSession.PromptDelegate.DateTimePrompt.Type.DATE -> {
                val dlg = DatePickerDialog(activity, { _, y, mo, d ->
                    result.complete(prompt.confirm(String.format(Locale.US, "%04d-%02d-%02d", y, mo + 1, d)))
                }, cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), cal.get(Calendar.DAY_OF_MONTH))
                dlg.setOnCancelListener { result.complete(prompt.dismiss()) }
                dlg.show()
            }
            GeckoSession.PromptDelegate.DateTimePrompt.Type.DATETIME_LOCAL -> {
                parseTimeParts(def.substringAfter('T', ""), cal)
                val dateDlg = DatePickerDialog(activity, { _, y, mo, d ->
                    val timeDlg = TimePickerDialog(activity, { _, h, m ->
                        result.complete(prompt.confirm(String.format(Locale.US, "%04d-%02d-%02dT%02d:%02d", y, mo + 1, d, h, m)))
                    }, cal.get(Calendar.HOUR_OF_DAY), cal.get(Calendar.MINUTE), false)
                    timeDlg.setOnCancelListener { result.complete(prompt.dismiss()) }
                    timeDlg.show()
                }, cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), cal.get(Calendar.DAY_OF_MONTH))
                dateDlg.setOnCancelListener { result.complete(prompt.dismiss()) }
                dateDlg.show()
            }
            else -> {
                val input = EditText(activity).apply { setText(def) }
                AlertDialog.Builder(activity)
                    .setTitle(prompt.title?.ifBlank { null } ?: "Enter value")
                    .setView(wrapInput(input))
                    .setPositiveButton("OK") { _, _ -> result.complete(prompt.confirm(input.text.toString())) }
                    .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
                    .setOnCancelListener { result.complete(prompt.dismiss()) }
                    .show()
            }
        }
        return result
    }

    override fun onColorPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.ColorPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val input = EditText(activity).apply { setText(prompt.defaultValue ?: "#000000") }
        AlertDialog.Builder(activity)
            .setTitle(prompt.title?.ifBlank { null } ?: "Pick color (hex)")
            .setView(wrapInput(input))
            .setPositiveButton("OK") { _, _ -> result.complete(prompt.confirm(input.text.toString().trim())) }
            .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.dismiss()) }
            .setOnCancelListener { result.complete(prompt.dismiss()) }
            .show()
        return result
    }

    override fun onFilePrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.FilePrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val isFolder = prompt.type == GeckoSession.PromptDelegate.FilePrompt.Type.FOLDER
        val intent = if (isFolder) {
            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
        } else {
            Intent(Intent.ACTION_GET_CONTENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                val normalized = normalizeMimeTypes(prompt.mimeTypes)
                type = if (normalized.size == 1) normalized[0] else "*/*"
                if (normalized.size > 1) {
                    putExtra(Intent.EXTRA_MIME_TYPES, normalized)
                }
                if (prompt.type == GeckoSession.PromptDelegate.FilePrompt.Type.MULTIPLE) {
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
            }
        }

        val launched = MainActivity.launchActivityForResult(activity, intent) { resultCode, data ->
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.complete(prompt.dismiss())
                return@launchActivityForResult
            }
            val clip = data.clipData
            if (clip != null && clip.itemCount > 0) {
                val uris = ArrayList<Uri>(clip.itemCount)
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i)?.uri?.let { uris.add(it) }
                }
                if (uris.isNotEmpty()) {
                    result.complete(prompt.confirm(activity, uris.toTypedArray()))
                } else {
                    result.complete(prompt.dismiss())
                }
            } else {
                val single = data.data
                if (single != null) {
                    result.complete(prompt.confirm(activity, single))
                } else {
                    result.complete(prompt.dismiss())
                }
            }
        }
        if (!launched) result.complete(prompt.dismiss())
        return result
    }

    override fun onFolderUploadPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.FolderUploadPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val name = prompt.directoryName ?: "folder"
        AlertDialog.Builder(activity)
            .setTitle("Upload files from \"$name\"?")
            .setMessage("This will upload all files in this folder to the site.")
            .setPositiveButton("Upload") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.ALLOW)) }
            .setNegativeButton("Cancel") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .setOnCancelListener { result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .show()
        return result
    }

    override fun onPopupPrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.PopupPrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) return completeDismiss(prompt)
        val result = GeckoResult<GeckoSession.PromptDelegate.PromptResponse>()
        val target = prompt.targetUri ?: "a new page"
        AlertDialog.Builder(activity)
            .setTitle("Allow pop-up?")
            .setMessage("This page wants to open $target")
            .setPositiveButton("Allow") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.ALLOW)) }
            .setNegativeButton("Block") { _, _ -> result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .setOnCancelListener { result.complete(prompt.confirm(AllowOrDeny.DENY)) }
            .show()
        return result
    }

    override fun onSharePrompt(
        session: GeckoSession,
        prompt: GeckoSession.PromptDelegate.SharePrompt
    ): GeckoResult<GeckoSession.PromptDelegate.PromptResponse> {
        if (!isActivityUsable()) {
            return GeckoResult.fromValue(prompt.confirm(GeckoSession.PromptDelegate.SharePrompt.Result.ABORT))
        }
        val shareText = listOfNotNull(prompt.text?.takeIf { it.isNotBlank() }, prompt.uri?.takeIf { it.isNotBlank() })
            .joinToString("\n")
        return try {
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                if (!prompt.title.isNullOrBlank()) putExtra(Intent.EXTRA_SUBJECT, prompt.title)
                putExtra(Intent.EXTRA_TEXT, shareText)
            }
            activity.startActivity(Intent.createChooser(send, prompt.title ?: "Share"))
            GeckoResult.fromValue(prompt.confirm(GeckoSession.PromptDelegate.SharePrompt.Result.SUCCESS))
        } catch (_: Exception) {
            GeckoResult.fromValue(prompt.confirm(GeckoSession.PromptDelegate.SharePrompt.Result.FAILURE))
        }
    }

    private fun wrapInput(input: EditText): LinearLayout {
        val pad = (20 * activity.resources.displayMetrics.density).toInt()
        return LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad / 2, pad, 0)
            addView(input)
        }
    }

    private fun flattenChoices(
        choices: Array<GeckoSession.PromptDelegate.ChoicePrompt.Choice>?
    ): List<GeckoSession.PromptDelegate.ChoicePrompt.Choice> {
        if (choices == null) return emptyList()
        val out = mutableListOf<GeckoSession.PromptDelegate.ChoicePrompt.Choice>()
        for (c in choices) {
            if (c.separator) continue
            if (!c.items.isNullOrEmpty()) {
                out.addAll(flattenChoices(c.items))
            } else {
                out.add(c)
            }
        }
        return out
    }

    private fun normalizeMimeTypes(raw: Array<String>?): Array<String> {
        if (raw.isNullOrEmpty()) return arrayOf("*/*")
        val mimeMap = MimeTypeMap.getSingleton()
        val list = raw.mapNotNull { entry ->
            val trimmed = entry.trim()
            when {
                trimmed.isEmpty() -> null
                trimmed.startsWith(".") -> mimeMap.getMimeTypeFromExtension(trimmed.drop(1).lowercase(Locale.ROOT))
                trimmed.contains("/") -> trimmed
                else -> null
            }
        }.distinct()
        return if (list.isEmpty()) arrayOf("*/*") else list.toTypedArray()
    }

    private fun parseDateParts(raw: String, cal: Calendar) {
        val parts = raw.substringBefore('T').split('-')
        if (parts.size == 3) {
            parts[0].toIntOrNull()?.let { cal.set(Calendar.YEAR, it) }
            parts[1].toIntOrNull()?.let { cal.set(Calendar.MONTH, (it - 1).coerceIn(0, 11)) }
            parts[2].toIntOrNull()?.let { cal.set(Calendar.DAY_OF_MONTH, it.coerceIn(1, 31)) }
        }
    }

    private fun parseTimeParts(raw: String, cal: Calendar) {
        val parts = raw.split(':')
        if (parts.size >= 2) {
            parts[0].toIntOrNull()?.let { cal.set(Calendar.HOUR_OF_DAY, it.coerceIn(0, 23)) }
            parts[1].toIntOrNull()?.let { cal.set(Calendar.MINUTE, it.coerceIn(0, 59)) }
        }
    }
}
