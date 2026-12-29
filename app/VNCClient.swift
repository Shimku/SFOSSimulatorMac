// Minimal RFB (VNC) client for QEMU's VNC server on a Unix socket.
// Raw + CopyRect + DesktopSize encodings, 32-bit true colour. Enough for a local simulator.
// SPDX-License-Identifier: Apache-2.0
import Foundation
import CoreGraphics

final class VNCClient {
    let path: String
    private var fd: Int32 = -1
    private(set) var width = 0
    private(set) var height = 0
    private var fb: UnsafeMutablePointer<UInt8>?
    private let lock = NSLock()
    private let writeQueue = DispatchQueue(label: "vnc.write")
    private var closed = false

    var onFrame: (() -> Void)?
    var onResize: ((Int, Int) -> Void)?
    var onDisconnect: (() -> Void)?

    init(path: String) { self.path = path }

    enum VNCError: Error { case connect(String), protocolError(String), closed }

    func connect() throws {
        fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw VNCError.connect("socket()") }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: addr.sun_path) else { throw VNCError.connect("socket path too long") }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            raw.copyBytes(from: bytes)
            raw[bytes.count] = 0
        }
        let ok = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if ok != 0 { Darwin.close(fd); fd = -1; throw VNCError.connect(String(cString: strerror(errno))) }
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
        try handshake()
        let t = Thread { [weak self] in self?.readLoop() }
        t.qualityOfService = .userInteractive
        t.start()
    }

    func disconnect() {
        closed = true
        if fd >= 0 { shutdown(fd, SHUT_RDWR); Darwin.close(fd); fd = -1 }
    }

    // MARK: framebuffer access

    /// Copy of the current framebuffer as a CGImage (BGRX, little-endian 32-bit).
    func snapshot() -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        guard let fb, width > 0, height > 0 else { return nil }
        let data = Data(bytes: fb, count: width * height * 4)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Copies the framebuffer (BGRX) into a buffer of the same size; false if the size differs.
    func copyFrame(into dst: UnsafeMutableRawPointer, bytesPerRow: Int, width w: Int, height h: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let fb, w == width, h == height else { return false }
        for row in 0..<h { memcpy(dst + row * bytesPerRow, fb + row * w * 4, w * 4) }
        return true
    }

    // MARK: client -> server

    func pointer(x: Int, y: Int, buttons: UInt8) {
        let cx = UInt16(max(0, min(width - 1, x))), cy = UInt16(max(0, min(height - 1, y)))
        send([5, buttons, UInt8(cx >> 8), UInt8(cx & 0xff), UInt8(cy >> 8), UInt8(cy & 0xff)])
    }

    func key(_ keysym: UInt32, down: Bool) {
        send([4, down ? 1 : 0, 0, 0, UInt8(keysym >> 24), UInt8((keysym >> 16) & 0xff), UInt8((keysym >> 8) & 0xff), UInt8(keysym & 0xff)])
    }

    private func requestUpdate(incremental: Bool) {
        let w = UInt16(width), h = UInt16(height)
        send([3, incremental ? 1 : 0, 0, 0, 0, 0, UInt8(w >> 8), UInt8(w & 0xff), UInt8(h >> 8), UInt8(h & 0xff)])
    }

    private func send(_ bytes: [UInt8]) {
        writeQueue.async { [weak self] in
            guard let self, self.fd >= 0 else { return }
            var off = 0
            while off < bytes.count {
                let n = bytes.withUnsafeBytes { Darwin.write(self.fd, $0.baseAddress! + off, bytes.count - off) }
                if n <= 0 { return }
                off += n
            }
        }
    }

    // MARK: server -> client

    private func readFully(_ p: UnsafeMutableRawPointer, _ n: Int) throws {
        var off = 0
        while off < n {
            let r = Darwin.read(fd, p + off, n - off)
            if r <= 0 { throw VNCError.closed }
            off += r
        }
    }

    private func read(_ n: Int) throws -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: n)
        try buf.withUnsafeMutableBytes { try readFully($0.baseAddress!, n) }
        return buf
    }

    private func u16(_ b: [UInt8], _ i: Int) -> Int { Int(b[i]) << 8 | Int(b[i + 1]) }
    private func u32(_ b: [UInt8], _ i: Int) -> Int { Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) }

    private func handshake() throws {
        let version = try read(12)
        guard String(bytes: version, encoding: .ascii)?.hasPrefix("RFB ") == true else { throw VNCError.protocolError("not a VNC server") }
        // Blocking writes during the handshake, before the read thread starts
        func put(_ b: [UInt8]) { _ = b.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!, b.count) } }
        put(Array("RFB 003.008\n".utf8))
        let count = Int(try read(1)[0])
        if count == 0 { throw VNCError.protocolError("server refused the connection") }
        let types = try read(count)
        guard types.contains(1) else { throw VNCError.protocolError("server wants a password") }
        put([1])
        guard u32(try read(4), 0) == 0 else { throw VNCError.protocolError("security handshake failed") }
        put([1]) // ClientInit: shared
        let si = try read(24)
        resize(u16(si, 0), u16(si, 2))
        _ = try read(u32(si, 20)) // desktop name
        // 32 bpp, depth 24, little endian, true colour, R<<16 G<<8 B
        put([0, 0, 0, 0, 32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0])
        // encodings: Raw, CopyRect, DesktopSize
        let encs: [Int32] = [0, 1, -223]
        var msg: [UInt8] = [2, 0, 0, UInt8(encs.count)]
        for e in encs { let u = UInt32(bitPattern: e); msg += [UInt8(u >> 24), UInt8((u >> 16) & 0xff), UInt8((u >> 8) & 0xff), UInt8(u & 0xff)] }
        put(msg)
        requestUpdate(incremental: false)
    }

    private func resize(_ w: Int, _ h: Int) {
        lock.lock()
        fb?.deallocate()
        width = w; height = h
        fb = UnsafeMutablePointer<UInt8>.allocate(capacity: max(1, w * h * 4))
        fb!.initialize(repeating: 0, count: max(1, w * h * 4))
        lock.unlock()
        onResize?(w, h)
    }

    private func readLoop() {
        do {
            while !closed {
                let type = try read(1)[0]
                switch type {
                case 0: try readUpdate()
                case 2: break // bell
                case 3: // server cut text
                    let h = try read(7)
                    _ = try read(u32(h, 3))
                default:
                    throw VNCError.protocolError("unexpected message \(type)")
                }
            }
        } catch {}
        if !closed { disconnect(); onDisconnect?() }
    }

    private func readUpdate() throws {
        let h = try read(3)
        let rects = u16(h, 1)
        for _ in 0..<rects {
            let r = try read(12)
            let x = u16(r, 0), y = u16(r, 2), w = u16(r, 4), hgt = u16(r, 6)
            let enc = Int32(bitPattern: UInt32(u32(r, 8)))
            switch enc {
            case 0: // Raw
                lock.lock()
                let ok = fb != nil && x + w <= width && y + hgt <= height
                lock.unlock()
                if ok {
                    for row in 0..<hgt {
                        // the read thread is the only writer, so writing outside the lock is fine;
                        // snapshot() may catch a half-updated rectangle at worst
                        try readFully(fb! + ((y + row) * width + x) * 4, w * 4)
                    }
                } else {
                    _ = try read(w * hgt * 4)
                }
            case 1: // CopyRect
                let s = try read(4)
                let sx = u16(s, 0), sy = u16(s, 2)
                lock.lock()
                if let fb, x + w <= width, y + hgt <= height, sx + w <= width, sy + hgt <= height {
                    let tmp = UnsafeMutablePointer<UInt8>.allocate(capacity: w * hgt * 4)
                    for row in 0..<hgt { memcpy(tmp + row * w * 4, fb + ((sy + row) * width + sx) * 4, w * 4) }
                    for row in 0..<hgt { memcpy(fb + ((y + row) * width + x) * 4, tmp + row * w * 4, w * 4) }
                    tmp.deallocate()
                }
                lock.unlock()
            case -223: // DesktopSize
                resize(w, hgt)
            default:
                throw VNCError.protocolError("unsupported encoding \(enc)")
            }
        }
        onFrame?()
        requestUpdate(incremental: true)
    }
}
