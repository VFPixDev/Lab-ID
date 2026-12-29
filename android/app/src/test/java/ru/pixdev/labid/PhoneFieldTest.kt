package ru.pixdev.labid

import org.junit.Assert.*
import org.junit.Test

class PhoneFieldTest {
    private val formatted = "(900) 000-00-00"

    @Test fun writeAndEraseWithoutTouchingCountryCode() {
        var current = PhoneEdit("", 0)
        for ((i, c) in "9000000000".withIndex()) {
            current = checkNotNull(editPhone(current.text, current.caret, current.caret, c.toString()))
            assertEquals(current.text.length, current.caret)
            if (i == 0) assertEquals("(9", current.text)
            if (i == 2) assertEquals("(900)", current.text)
            if (i < 9) assertNull(normalizePhone(current.text))
        }
        assertEquals(formatted, current.text)
        assertEquals("+79000000000", normalizePhone(current.text))
        assertNull(editPhone(current.text, current.caret, current.caret, "2"))
        repeat(10) {
            current = checkNotNull(editPhone(current.text, current.caret - 1, current.caret, ""))
            assertEquals(current.text.length, current.caret)
        }
        assertEquals(PhoneEdit("", 0), current)
    }

    @Test fun pasteOrRestoreNumberWithOnlyOneCountryCode() {
        for (number in listOf("+79000000000", "79000000000", "89000000000", "9000000000",
            "+7 (900) 000-00-00", "8\u00a0(900)\u202f000‑00‑00")) {
            for (initial in listOf("", "(12", formatted)) {
                val result = checkNotNull(editPhone(initial, initial.length, initial.length, number))
                assertEquals(PhoneEdit(formatted, formatted.length), result)
                assertEquals("+79000000000", normalizePhone(result.text))
            }
        }
        assertEquals("(700) 000-00-00", editPhone("", 0, 0, "7000000000")?.text)
        assertEquals("(800) 000-00-00", editPhone("", 0, 0, "8000000000")?.text)
    }

    @Test fun editsStayNextToTheChangedDigit() {
        assertEquals(PhoneEdit("(940) 000-00-00", 3), editPhone(formatted, 2, 3, "4"))
        assertEquals(PhoneEdit("(900) 000-00-0", 8), editPhone(formatted, 9, 10, ""))
        assertEquals(PhoneEdit("(90", 3), editPhone("(900)", 4, 5, ""))
        assertEquals(PhoneEdit("", 0), editPhone(formatted, 0, formatted.length, ""))
        assertEquals(PhoneEdit("(9", 2), editPhone(formatted, 0, formatted.length, "9"))
        for (input in listOf("+19000000000", "900000000000", "9000000000x", "9+000000000", "+7"))
            assertNull(editPhone("", 0, 0, input))
    }
}
