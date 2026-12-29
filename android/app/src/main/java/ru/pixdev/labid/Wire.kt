package ru.pixdev.labid

import org.msgpack.core.MessagePack
import org.msgpack.core.MessageUnpacker
import org.msgpack.value.ValueType
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction

internal typealias Fields = Map<String, Any?>

internal class Packet(val cmd: Int, val seq: Int, val opcode: Int, val payload: Any?)

/** Protocol 10. Limits are applied before allocating MessagePack data. */
internal object Wire {
    const val LIMIT = 8 * 1024 * 1024
    private val config = MessagePack.UnpackerConfig()
        .withStringSizeLimit(LIMIT)
        .withActionOnMalformedString(CodingErrorAction.REPORT)
        .withActionOnUnmappableString(CodingErrorAction.REPORT)

    fun encode(seq: Int, opcode: Int, fields: Fields? = null, cmd: Int = 0): ByteArray {
        val body = MessagePack.newDefaultBufferPacker().use { out ->
            fun write(value: Any?) {
                when (value) {
                    null -> out.packNil()
                    is String -> out.packString(value)
                    is Boolean -> out.packBoolean(value)
                    is Int -> out.packInt(value)
                    is Map<*, *> -> {
                        out.packMapHeader(value.size)
                        value.forEach { (key, v) -> out.packString(key as String); write(v) }
                    }
                    else -> error("unsupported field")
                }
            }
            if (fields != null) write(fields)
            out.toByteArray()
        }
        require(body.size <= LIMIT)
        return ByteBuffer.allocate(10 + body.size).put(10).put(cmd.toByte())
            .putShort(seq.toShort()).putShort(opcode.toShort()).putInt(body.size).put(body).array()
    }

    fun decode(raw: ByteArray): Packet {
        require(raw.size in 10..LIMIT + 10)
        val wire = ByteBuffer.wrap(raw)
        require(wire.get().toInt() == 10)
        val cmd = wire.get().toInt() and 255
        val seq = wire.short.toInt()
        val opcode = wire.short.toInt()
        val size = wire.int
        require(size and 0xffffff == wire.remaining())
        if (!wire.hasRemaining()) {
            require(size == 0)
            return Packet(cmd, seq, opcode, null)
        }
        val payload = if (size ushr 24 != 0) decompress(wire) else wire.slice()
        return Packet(cmd, seq, opcode, Reader().unpack(payload, 0))
    }

    private class Reader {
        private var budget = 200_000
        fun unpack(data: ByteBuffer, depth: Int): Any? = config.newUnpacker(data).use { input ->
            read(input, depth).also { require(!input.hasNext()) }
        }

        private fun read(input: MessageUnpacker, depth: Int): Any? {
            require(depth <= 32 && --budget >= 0)
            return when (input.nextFormat.valueType) {
                ValueType.NIL -> { input.unpackNil(); null }
                ValueType.BOOLEAN -> input.unpackBoolean()
                ValueType.INTEGER -> input.unpackBigInteger().let { if (it.bitLength() <= 63) it.toLong() else it }
                ValueType.FLOAT -> input.unpackDouble().also { require(it.isFinite()) }
                ValueType.STRING -> input.unpackString()
                ValueType.BINARY -> input.readPayload(input.unpackBinaryHeader().also { require(it in 0..LIMIT) })
                ValueType.ARRAY -> List(input.unpackArrayHeader().also { require(it in 0..minOf(budget, 100_000)) }) {
                    read(input, depth + 1)
                }
                ValueType.MAP -> buildMap<String, Any?> {
                    repeat(input.unpackMapHeader().also { require(it in 0..budget / 2) }) {
                        val key = read(input, depth + 1)
                        require(key is Number || key is String)
                        require(!containsKey(key.toString()))
                        put(key.toString(), read(input, depth + 1))
                    }
                }
                ValueType.EXTENSION -> {
                    val header = input.unpackExtensionTypeHeader()
                    require(header.length in 0..LIMIT)
                    if (header.type.toInt() == 1) {
                        // This extension contains exactly one nested MessagePack object.
                        val end = input.totalReadBytes + header.length
                        read(input, depth + 1).also { require(input.totalReadBytes == end) }
                    } else {
                        input.readPayloadAsReference(header.length)
                        null
                    }
                }
            }
        }
    }

    private fun decompress(input: ByteBuffer): ByteBuffer {
        var out = ByteArray(minOf(LIMIT, 2 * input.remaining()))
        var size = 0
        fun reserve(length: Int) {
            require(length in 0..LIMIT - size)
            if (out.size < size + length) out = out.copyOf(minOf(LIMIT, maxOf(2 * out.size, size + length)))
        }
        fun unsigned() = input.get().toInt() and 255
        fun length(base: Int): Int {
            var n = base
            if (base == 15) do {
                val extra = unsigned()
                n += extra
                require(n <= LIMIT)
            } while (extra == 255)
            return n
        }
        while (input.hasRemaining()) {
            val token = unsigned()
            val literals = length(token ushr 4)
            require(literals <= input.remaining())
            reserve(literals)
            input.get(out, size, literals)
            size += literals
            if (!input.hasRemaining()) break
            val offset = unsigned() or (unsigned() shl 8)
            require(offset in 1..size)
            val match = length(token and 15) + 4
            reserve(match)
            repeat(match) { out[size] = out[size - offset]; size++ }
        }
        return ByteBuffer.wrap(out, 0, size)
    }
}
