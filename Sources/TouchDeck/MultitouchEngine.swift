import Foundation
import CoreGraphics
import Darwin

// MARK: - Private MultitouchSupport.framework C-ABI Structs (96 bytes on arm64/x86_64 LP64)

private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var pathIndex: Int32
    var state: Int32          // 3=makeTouch, 4=touching, 5=breakTouch
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

// MARK: - Function Signatures

private typealias MTContactCallback = @convention(c) (
    UnsafeMutableRawPointer?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32

private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
private typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
private typealias MTDeviceIsBuiltInFn = @convention(c) (UnsafeMutableRawPointer) -> Bool
private typealias MTDeviceSupportsActuationFn = @convention(c) (UnsafeMutableRawPointer) -> Bool
private typealias MTDeviceGetDeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
private typealias MTDeviceGetSensorSurfaceDimensionsFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
private typealias MTRegisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallback) -> Void
private typealias MTUnregisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallback?) -> Void

private typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> Unmanaged<CFTypeRef>?
private typealias MTActuatorOpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
private typealias MTActuatorCloseFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
private typealias MTActuatorActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32

// Global trampoline target (MultitouchSupport C callback doesn't pass Swift context)
private weak var sharedEngine: MultitouchEngine?

private let globalTouchCallback: MTContactCallback = { _, rawData, numFingers, timestamp, _ in
    guard let engine = sharedEngine else { return 0 }
    if numFingers <= 0 || rawData == nil {
        engine.dispatchFrame([])
        return 0
    }
    let count = Int(numFingers)
    let buffer = UnsafeBufferPointer(
        start: rawData!.assumingMemoryBound(to: MTTouch.self),
        count: count
    )
    var active: [TouchContact] = []
    active.reserveCapacity(count)

    for touch in buffer {
        // 3 = makeTouch, 4 = touching (keep active fingers only; breakTouch=5 naturally clears on next frame)
        if touch.state == 3 || touch.state == 4 {
            let nx = CGFloat(max(0, min(1, touch.normalizedVector.position.x)))
            let ny = CGFloat(max(0, min(1, touch.normalizedVector.position.y)))
            let vx = CGFloat(touch.normalizedVector.velocity.x)
            let vy = CGFloat(touch.normalizedVector.velocity.y)
            active.append(
                TouchContact(
                    id: touch.fingerID,
                    position: CGPoint(x: nx, y: ny),
                    velocity: CGPoint(x: vx, y: vy),
                    zTotal: touch.zTotal,
                    majorAxis: touch.majorAxis,
                    minorAxis: touch.minorAxis,
                    angle: touch.angle,
                    timestamp: touch.timestamp > 0 ? touch.timestamp : timestamp
                )
            )
        }
    }
    engine.dispatchFrame(active)
    return 0
}

// MARK: - Device Metadata

public struct TrackpadDeviceInfo: Equatable, Sendable {
    public let deviceCount: Int
    public let builtInDetected: Bool
    public let supportsActuation: Bool
    public let aspectRatio: CGFloat // width / height
    public let widthMM: Double
    public let heightMM: Double

    public static let fallback = TrackpadDeviceInfo(
        deviceCount: 0,
        builtInDetected: false,
        supportsActuation: false,
        aspectRatio: 1.56,
        widthMM: 130,
        heightMM: 83
    )
}

// MARK: - MultitouchEngine

public final class MultitouchEngine {
    public var onTouchesChanged: (([TouchContact]) -> Void)?
    public private(set) var deviceInfo: TrackpadDeviceInfo = .fallback
    public private(set) var isRunning: Bool = false

    private var handle: UnsafeMutableRawPointer?
    private var devices: [UnsafeMutableRawPointer] = []
    private var retainedDeviceRefs: [CFTypeRef] = []
    private var actuatorRef: CFTypeRef?
    private var actuatorPtr: UnsafeMutableRawPointer?

    // Dynamically resolved symbols
    private var fnCreateList: MTDeviceCreateListFn?
    private var fnStart: MTDeviceStartFn?
    private var fnStop: MTDeviceStopFn?
    private var fnIsBuiltIn: MTDeviceIsBuiltInFn?
    private var fnSupportsActuation: MTDeviceSupportsActuationFn?
    private var fnGetDeviceID: MTDeviceGetDeviceIDFn?
    private var fnGetDimensions: MTDeviceGetSensorSurfaceDimensionsFn?
    private var fnRegisterCallback: MTRegisterContactFrameCallbackFn?
    private var fnUnregisterCallback: MTUnregisterContactFrameCallbackFn?
    private var fnActuatorCreate: MTActuatorCreateFromDeviceIDFn?
    private var fnActuatorOpen: MTActuatorOpenFn?
    private var fnActuatorClose: MTActuatorCloseFn?
    private var fnActuatorActuate: MTActuatorActuateFn?

    public init() {
        loadFramework()
    }

    deinit {
        stop()
    }

    private func loadFramework() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY) else {
            return
        }
        handle = h
        if let sym = dlsym(h, "MTDeviceCreateList") {
            fnCreateList = unsafeBitCast(sym, to: MTDeviceCreateListFn.self)
        }
        if let sym = dlsym(h, "MTDeviceStart") {
            fnStart = unsafeBitCast(sym, to: MTDeviceStartFn.self)
        }
        if let sym = dlsym(h, "MTDeviceStop") {
            fnStop = unsafeBitCast(sym, to: MTDeviceStopFn.self)
        }
        if let sym = dlsym(h, "MTDeviceIsBuiltIn") {
            fnIsBuiltIn = unsafeBitCast(sym, to: MTDeviceIsBuiltInFn.self)
        }
        if let sym = dlsym(h, "MTDeviceSupportsActuation") {
            fnSupportsActuation = unsafeBitCast(sym, to: MTDeviceSupportsActuationFn.self)
        }
        if let sym = dlsym(h, "MTDeviceGetDeviceID") {
            fnGetDeviceID = unsafeBitCast(sym, to: MTDeviceGetDeviceIDFn.self)
        }
        if let sym = dlsym(h, "MTDeviceGetSensorSurfaceDimensions") {
            fnGetDimensions = unsafeBitCast(sym, to: MTDeviceGetSensorSurfaceDimensionsFn.self)
        }
        if let sym = dlsym(h, "MTRegisterContactFrameCallback") {
            fnRegisterCallback = unsafeBitCast(sym, to: MTRegisterContactFrameCallbackFn.self)
        }
        if let sym = dlsym(h, "MTUnregisterContactFrameCallback") {
            fnUnregisterCallback = unsafeBitCast(sym, to: MTUnregisterContactFrameCallbackFn.self)
        }
        if let sym = dlsym(h, "MTActuatorCreateFromDeviceID") {
            fnActuatorCreate = unsafeBitCast(sym, to: MTActuatorCreateFromDeviceIDFn.self)
        }
        if let sym = dlsym(h, "MTActuatorOpen") {
            fnActuatorOpen = unsafeBitCast(sym, to: MTActuatorOpenFn.self)
        }
        if let sym = dlsym(h, "MTActuatorClose") {
            fnActuatorClose = unsafeBitCast(sym, to: MTActuatorCloseFn.self)
        }
        if let sym = dlsym(h, "MTActuatorActuate") {
            fnActuatorActuate = unsafeBitCast(sym, to: MTActuatorActuateFn.self)
        }
    }

    public func start() {
        stop()
        guard let fnCreateList, let fnStart, let fnRegisterCallback else {
            deviceInfo = .fallback
            return
        }

        sharedEngine = self

        guard let cfList = fnCreateList()?.takeRetainedValue() else {
            deviceInfo = .fallback
            return
        }

        let count = CFArrayGetCount(cfList)
        guard count > 0 else {
            deviceInfo = .fallback
            return
        }

        var foundBuiltIn = false
        var foundActuation = false
        var chosenW: Int32 = 13000
        var chosenH: Int32 = 8300
        var actuatorDeviceID: UInt64 = 0

        for i in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(cfList, i) else { continue }
            let devPtr = UnsafeMutableRawPointer(mutating: rawPtr)
            let cfObj = Unmanaged<CFTypeRef>.fromOpaque(devPtr).takeUnretainedValue()
            retainedDeviceRefs.append(cfObj)
            devices.append(devPtr)

            let builtIn = fnIsBuiltIn?(devPtr) ?? false
            let actuate = fnSupportsActuation?(devPtr) ?? false
            if builtIn { foundBuiltIn = true }
            if actuate { foundActuation = true }

            var w: Int32 = 0
            var h: Int32 = 0
            if fnGetDimensions?(devPtr, &w, &h) == 0, w > 0, h > 0 {
                if builtIn || actuatorDeviceID == 0 {
                    chosenW = w
                    chosenH = h
                }
            }

            if actuate && actuatorDeviceID == 0 {
                var did: UInt64 = 0
                if fnGetDeviceID?(devPtr, &did) == 0, did != 0 {
                    actuatorDeviceID = did
                }
            }

            fnRegisterCallback(devPtr, globalTouchCallback)
            _ = fnStart(devPtr, 0)
        }

        // Open hardware Taptic Engine actuator if available
        if actuatorDeviceID != 0, let fnActuatorCreate, let fnActuatorOpen {
            if let ref = fnActuatorCreate(actuatorDeviceID)?.takeRetainedValue() {
                let ptr = Unmanaged.passUnretained(ref).toOpaque()
                if fnActuatorOpen(ptr) == 0 {
                    actuatorRef = ref
                    actuatorPtr = ptr
                }
            }
        }

        let aspect = max(1.1, min(2.0, CGFloat(chosenW) / CGFloat(max(chosenH, 1))))
        deviceInfo = TrackpadDeviceInfo(
            deviceCount: devices.count,
            builtInDetected: foundBuiltIn,
            supportsActuation: foundActuation && actuatorPtr != nil,
            aspectRatio: aspect,
            widthMM: Double(chosenW) / 100.0,
            heightMM: Double(chosenH) / 100.0
        )
        isRunning = !devices.isEmpty
    }

    public func stop() {
        if let ptr = actuatorPtr {
            _ = fnActuatorClose?(ptr)
            actuatorPtr = nil
            actuatorRef = nil
        }

        for dev in devices {
            fnUnregisterCallback?(dev, globalTouchCallback)
            _ = fnStop?(dev)
        }
        devices.removeAll()
        retainedDeviceRefs.removeAll()
        isRunning = false
    }

    /// Fires a raw Taptic Engine actuation pulse on the trackpad hardware.
    /// Common actuation IDs on Force Touch trackpads:
    /// 1 = weak tick, 2 = medium click, 3 = weak tap, 6 = strong click, 15 = subtle alignment.
    @discardableResult
    public func actuateHardware(id: Int32, strength: Float = 0.0) -> Bool {
        guard let ptr = actuatorPtr, let fnActuatorActuate else { return false }
        let res = fnActuatorActuate(ptr, id, 0, strength, 0)
        return res == 0
    }

    fileprivate func dispatchFrame(_ contacts: [TouchContact]) {
        onTouchesChanged?(contacts)
    }
}
