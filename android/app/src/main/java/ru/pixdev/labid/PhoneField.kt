package ru.pixdev.labid

import android.text.Editable
import android.text.TextWatcher
import android.widget.EditText

internal data class PhoneEdit(val text: String, val caret: Int)

private fun Char.isPhoneDigit() = this in '0'..'9'

// Map the selection through digit positions so inserting or removing a separator
// does not move the cursor to the end of the field.
internal fun editPhone(previous: String, start: Int, end: Int, replacement: String): PhoneEdit? {
    if (start !in 0..previous.length || end !in start..previous.length || replacement.length > 64) return null
    val part = replacement.trim()
    if (part.any { !it.isPhoneDigit() && !it.isWhitespace() && it !in "+()-‐‑–" }) return null
    if ('+' in part.drop(1)) return null
    val incoming = part.filter { it.isPhoneDigit() }
    val insert = when {
        part.startsWith("+") -> if (incoming.startsWith('7')) incoming.drop(1) else return null
        incoming.length == 11 && incoming.first() in "78" -> incoming.drop(1)
        else -> incoming
    }
    if (replacement.isNotEmpty() && insert.isEmpty()) return null
    val digits = previous.filter { it.isPhoneDigit() }
    var from = previous.take(start).count { it.isPhoneDigit() }
    var to = previous.take(end).count { it.isPhoneDigit() }
    if (insert.length == 10) {
        // A pasted full number replaces even a partially entered number.
        from = 0
        to = digits.length
    } else if (replacement.isEmpty() && end > start && from == to && from > 0) {
        from--
    }
    val local = digits.replaceRange(from, to, insert)
    if (local.length > 10) return null
    val target = from + insert.length
    var caret = 0
    val formatted = buildString {
        for ((i, digit) in local.withIndex()) {
            when (i) {
                0 -> append('(')
                3 -> append(") ")
                6, 8 -> append('-')
            }
            if (i == target) caret = length
            append(digit)
        }
        if (local.length == 3) append(')')
        if (target == local.length) caret = length
    }
    return PhoneEdit(formatted, caret)
}

internal fun EditText.watchPhone(onEmpty: (Boolean) -> Unit) {
    addTextChangedListener(object : TextWatcher {
        private var formatting = false
        private var previous = ""
        private var cursor = 0
        private var pending: PhoneEdit? = null

        override fun beforeTextChanged(s: CharSequence, start: Int, count: Int, after: Int) {
            if (formatting) return
            previous = s.toString()
            cursor = selectionStart.takeIf { it in 0..s.length } ?: start
        }

        override fun onTextChanged(s: CharSequence, start: Int, before: Int, count: Int) {
            if (formatting) return
            pending = editPhone(previous, start, start + before, s.substring(start, start + count))
        }

        override fun afterTextChanged(s: Editable) {
            if (formatting) return
            val change = pending ?: PhoneEdit(previous, cursor)
            formatting = true
            try {
                if (change.text != s.toString()) s.replace(0, s.length, change.text)
                setSelection(change.caret)
                onEmpty(s.isEmpty())
            } finally {
                formatting = false
            }
        }
    })
}
