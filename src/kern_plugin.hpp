//
//  kern_plugin.hpp
//  SharpScaler
//
//  Core plugin class: boot-arg configuration, kill-switch protection,
//  Intel KBL/CFL/ICL framebuffer & IOGraphicsFamily hooking (conflict-free with WhateverGreen),
//  full Intel PRM Pipe Scaler programming (PS_CTRL -> PS_WIN_POS -> PS_WIN_SZ + Gen11 PS_COEF),
//  output geometry modes (Fullscreen / 1:1 Centered / Integer Scale),
//  runtime IOService::setProperties control, and IORegistry status mirroring.
//

#ifndef kern_plugin_hpp
#define kern_plugin_hpp

#include <Headers/kern_patcher.hpp>
#include <IOKit/IONotifier.h>
#include <IOKit/IOService.h>
#include <IOKit/graphics/IOFramebuffer.h>
#include <stdatomic.h>
#include <stdint.h>

class SharpScalerPlugin {
public:
	/**
	 *  Filter mode controlled via `ssfilter=<0..4>` (or `ssmode=<0..4>`) boot-arg,
	 *  or live at runtime via SharpScaler IOService::setProperties.
	 *  Default is Passthrough (0), which performs no MMIO writes.
	 */
	enum class FilterMode : uint32_t {
		Passthrough = 0, // Observe & log only, never modify scaler registers (safe default)
		Medium      = 1, // Intel PS_FILTER_MEDIUM (0 << 23)
		EdgeEnhance = 2, // Intel PS_FILTER_EDGE_ENHANCE (2 << 23)
		Bilinear    = 3, // Intel PS_FILTER_BILINEAR (3 << 23)
		Nearest     = 4, // Gen11 (ICL) programmable nearest-neighbor coefficients (PS_COEF + PS_FILTER_PROGRAMMED)
	};

	/**
	 *  Output window geometry mode controlled via `ssgeom=<0..2>` or runtime `SS_SetGeometry`.
	 */
	enum class GeometryMode : uint32_t {
		Fullscreen   = 0, // Original macOS stretched panel window (e.g. 0,0 1920x1080)
		Centered1To1 = 1, // Pixel-perfect 1:1 centered window (zero interpolation blur)
		IntegerScale = 2, // Largest integer multiple k*src centered on panel (e.g. 960x540 -> 2x 1920x1080)
	};

	/**
	 *  Detected Intel framebuffer kext generation.
	 */
	enum class FramebufferGen : uint32_t {
		Unknown = 0,
		Skylake,    // Gen9   (AppleIntelSKLGraphicsFramebuffer)
		KabyLake,   // Gen9.5 (AppleIntelKBLGraphicsFramebuffer)
		CoffeeLake, // Gen9.5 (AppleIntelCFLGraphicsFramebuffer)
		IceLake,    // Gen11  (AppleIntelICLLPGraphicsFramebuffer) - supports PS_COEF nearest-neighbor
	};

	/**
	 *  Initialize plugin state, verify kill-switch, parse boot arguments, and register Lilu callbacks.
	 */
	void init();

	/**
	 *  Clean up plugin state (called on unload / teardown if supported).
	 */
	void deinit();

	/**
	 *  Bind or clear the active SharpScaler IOService instance for IORegistry publishing.
	 */
	void setServiceInstance(IOService *service);

	/**
	 *  Called from SharpScaler::start() once the IOService is attached so cached properties are flushed.
	 */
	void onServiceAttached();

	/**
	 *  Apply a whitelisted runtime filter / HQ / geometry change requested via IOService::setProperties.
	 */
	IOReturn applyRuntimeOverride(bool hasFilter, uint32_t rawFilter, bool hasHq, bool hqEnabled, bool hasGeom, uint32_t rawGeom);

	/**
	 *  Human-readable names.
	 */
	static const char *filterModeName(FilterMode mode);
	static const char *geometryModeName(GeometryMode mode);
	static const char *framebufferGenName(FramebufferGen gen);

private:
	static bool isKillSwitchActive();
	bool supportsProgrammedCoefficients() const;

	void parseBootArgs();
	void updateConfigSummary();

	void publishString(const char *key, const char *value) const;
	void publishNumber(const char *key, uint64_t value) const;
	void syncCachedProperties() const;

	static void onKextLoad(void *user, KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size);
	static bool onControllerMatched(void *target, void *refCon, IOService *newService, IONotifier *notifier);

	void processKext(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size);
	void hookIntelFramebuffer(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size, FramebufferGen gen);
	void hookIOGraphics(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size);

	mach_vm_address_t safeSolveSymbol(KernelPatcher &patcher, size_t id, const char *symbol, mach_vm_address_t slide, size_t size);
	static void *resolveControllerFromFramebuffer(IOFramebuffer *framebuffer);

	uint32_t computeTargetPsCtrl(uint32_t currentCtrl) const;
	void computeTargetWindow(size_t scalerIdx, uint32_t srcW, uint32_t srcH, uint32_t currentPos, uint32_t currentSz, uint32_t &outPos, uint32_t &outSz);
	void avoidVBlankEvadeWindow(void *controller, uint8_t pipe, uint32_t activeHeight) const;
	void programNearestCoefficients(void *controller, uint32_t psCtrlOffset) const;

	bool applyScalerState(void *controller, const char *context, bool captureOriginalPanelWindow);
	void recordDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth, IOReturn ret, const char *source);
	void dumpScalerHardwareState(void *controller, const char *context);

	static IOReturn wrapIntelSetDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth);
	static IOReturn wrapIOFBSetDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth);
	static IOReturn wrapDeliverNotification(IOFramebuffer *framebuffer, IOIndex event, void *info);

	using t_ReadRegister32  = uint32_t (*)(void *, unsigned long);
	using t_WriteRegister32 = void (*)(void *, unsigned long, uint32_t);

	static SharpScalerPlugin *callbackInstance;

	_Atomic(bool) initialized = false;
	_Atomic(bool) disabled = false;
	_Atomic(bool) intelHooked = false;
	_Atomic(bool) iogfxHooked = false;
	_Atomic(bool) inScalerOp = false;
	_Atomic(uint64_t) snapshotCount = 0;
	_Atomic(uint64_t) applyCount = 0;
	_Atomic(uint64_t) modeChangeCount = 0;

	_Atomic(uint32_t) filterMode = static_cast<uint32_t>(FilterMode::Passthrough);
	_Atomic(uint32_t) geometryMode = static_cast<uint32_t>(GeometryMode::Fullscreen);
	_Atomic(bool) forceHqMode = false;
	_Atomic(bool) dryRun = false;
	bool logRegisters {false};

	FramebufferGen detectedGen {FramebufferGen::Unknown};
	_Atomic(void *) lastController = nullptr;
	_Atomic(IOService *) serviceInstance = nullptr;
	IONotifier *controllerNotifier {nullptr};

	// Captured native full-panel output window per scaler (for exact restoration from 1:1 / integer mode)
	static constexpr size_t kNumScalers = 5;
	uint32_t savedPanelPos[kNumScalers] {};
	uint32_t savedPanelSz[kNumScalers] {};

	// Cached status strings so early boot diagnostics survive until SharpScaler IOService attaches
	char cachedConfig[288] {};
	char cachedIntelFb[320] {};
	char cachedIOGfx[256] {};
	char cachedCapabilities[160] {};

	// Direct solved addresses of AppleIntelFramebufferController::Read/WriteRegister32 (never routed)
	mach_vm_address_t fnReadRegister32 {0};
	mach_vm_address_t fnWriteRegister32 {0};
	mach_vm_address_t orgIntelSetDisplayMode {0};
	mach_vm_address_t orgIOFBSetDisplayMode {0};
	mach_vm_address_t orgDeliverNotification {0};
};

extern SharpScalerPlugin sharpScaler;

#endif /* kern_plugin_hpp */
