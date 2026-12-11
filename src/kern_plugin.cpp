//
//  kern_plugin.cpp
//  SharpScaler
//
//  Core plugin lifecycle, kill-switch protection, boot-arg parsing,
//  Intel KBL/CFL/ICL framebuffer & IOGraphicsFamily KernelPatcher hooks,
//  full Intel PRM Pipe Scaler programming (PS_CTRL -> PS_WIN_POS -> PS_WIN_SZ + Gen11 PS_COEF),
//  output geometry modes (Fullscreen / 1:1 Centered / Integer Scale),
//  runtime IOService::setProperties control, and IORegistry status mirroring.
//

#include "kern_plugin.hpp"
#include "intel_scaler_regs.hpp"

#include <Headers/kern_api.hpp>
#include <Headers/kern_util.hpp>
#include <IOKit/IORegistryEntry.h>
#include <IOKit/IOService.h>
#include <IOKit/graphics/IOGraphicsTypes.h>

SharpScalerPlugin sharpScaler;
SharpScalerPlugin *SharpScalerPlugin::callbackInstance = nullptr;

namespace {

static const char *pathIntelSKLFb[] {
	"/System/Library/Extensions/AppleIntelSKLGraphicsFramebuffer.kext/Contents/MacOS/AppleIntelSKLGraphicsFramebuffer"
};

static const char *pathIntelKBLFb[] {
	"/System/Library/Extensions/AppleIntelKBLGraphicsFramebuffer.kext/Contents/MacOS/AppleIntelKBLGraphicsFramebuffer"
};

static const char *pathIntelCFLFb[] {
	"/System/Library/Extensions/AppleIntelCFLGraphicsFramebuffer.kext/Contents/MacOS/AppleIntelCFLGraphicsFramebuffer"
};

static const char *pathIntelICLFb[] {
	"/System/Library/Extensions/AppleIntelICLLPGraphicsFramebuffer.kext/Contents/MacOS/AppleIntelICLLPGraphicsFramebuffer"
};

static const char *pathIOGraphics[] {
	"/System/Library/Extensions/IOGraphicsFamily.kext/IOGraphicsFamily"
};

enum KextIndex : size_t {
	KextIntelSKLFb = 0,
	KextIntelKBLFb = 1,
	KextIntelCFLFb = 2,
	KextIntelICLFb = 3,
	KextIOGraphics = 4,
};

static KernelPatcher::KextInfo kextList[] {
	{
		"com.apple.driver.AppleIntelSKLGraphicsFramebuffer",
		pathIntelSKLFb,
		arrsize(pathIntelSKLFb),
		{},
		{},
		KernelPatcher::KextInfo::Unloaded
	},
	{
		"com.apple.driver.AppleIntelKBLGraphicsFramebuffer",
		pathIntelKBLFb,
		arrsize(pathIntelKBLFb),
		{},
		{},
		KernelPatcher::KextInfo::Unloaded
	},
	{
		"com.apple.driver.AppleIntelCFLGraphicsFramebuffer",
		pathIntelCFLFb,
		arrsize(pathIntelCFLFb),
		{},
		{},
		KernelPatcher::KextInfo::Unloaded
	},
	{
		"com.apple.driver.AppleIntelICLLPGraphicsFramebuffer",
		pathIntelICLFb,
		arrsize(pathIntelICLFb),
		{},
		{},
		KernelPatcher::KextInfo::Unloaded
	},
	{
		"com.apple.iokit.IOGraphicsFamily",
		pathIOGraphics,
		arrsize(pathIOGraphics),
		{ true }, // IOGraphicsFamily may already be loaded
		{},
		KernelPatcher::KextInfo::Unloaded
	},
};

// Target C++ mangled symbols for Intel Gen9/9.5/11 framebuffer & IOGraphicsFamily
static constexpr const char *kSymReadRegister32   = "__ZN31AppleIntelFramebufferController14ReadRegister32Em";
static constexpr const char *kSymWriteRegister32  = "__ZN31AppleIntelFramebufferController15WriteRegister32Emj";
static constexpr const char *kSymIntelSetMode     = "__ZN21AppleIntelFramebuffer14setDisplayModeEii";
static constexpr const char *kSymIntelHwSetMode   = "__ZN31AppleIntelFramebufferController9hwSetModeEP21AppleIntelFramebufferP21AppleIntelDisplayPathPNS_10CRTCParamsE";
static constexpr const char *kSymIOFBSetMode      = "__ZN13IOFramebuffer14setDisplayModeEii";
static constexpr const char *kSymIOFBDeliverNotif = "__ZN13IOFramebuffer30deliverFramebufferNotificationEiPv";

static_assert(arrsize(IntelScaler::kScalerRegs) == 5, "kNumScalers must match IntelScaler::kScalerRegs");

} // namespace

const char *SharpScalerPlugin::filterModeName(FilterMode mode) {
	switch (mode) {
		case FilterMode::Passthrough: return "passthrough";
		case FilterMode::Medium:      return "medium-7x5";
		case FilterMode::EdgeEnhance: return "edge-enhance";
		case FilterMode::Bilinear:    return "bilinear";
		case FilterMode::Nearest:     return "nearest-coef";
		default:                      return "unknown";
	}
}

const char *SharpScalerPlugin::geometryModeName(GeometryMode mode) {
	switch (mode) {
		case GeometryMode::Fullscreen:   return "fullscreen";
		case GeometryMode::Centered1To1: return "centered-1:1";
		case GeometryMode::IntegerScale: return "integer-scale";
		default:                         return "unknown";
	}
}

const char *SharpScalerPlugin::framebufferGenName(FramebufferGen gen) {
	switch (gen) {
		case FramebufferGen::Skylake:    return "AppleIntelSKLGraphicsFramebuffer (SKL/Gen9)";
		case FramebufferGen::KabyLake:   return "AppleIntelKBLGraphicsFramebuffer (KBL/Gen9.5)";
		case FramebufferGen::CoffeeLake: return "AppleIntelCFLGraphicsFramebuffer (CFL/Gen9.5)";
		case FramebufferGen::IceLake:    return "AppleIntelICLLPGraphicsFramebuffer (ICL/Gen11)";
		default:                         return "Unknown";
	}
}

bool SharpScalerPlugin::isKillSwitchActive() {
	return checkKernelArgument("-ssoff") || checkKernelArgument("-liluoff");
}

bool SharpScalerPlugin::supportsProgrammedCoefficients() const {
	return detectedGen == FramebufferGen::IceLake;
}

void SharpScalerPlugin::setServiceInstance(IOService *service) {
	atomic_store_explicit(&serviceInstance, service, memory_order_release);
}

void SharpScalerPlugin::onServiceAttached() {
	syncCachedProperties();
	void *ctrl = atomic_load_explicit(&lastController, memory_order_acquire);
	if (ctrl)
		dumpScalerHardwareState(ctrl, "service-attached");
}

void SharpScalerPlugin::publishString(const char *key, const char *value) const {
	auto *service = atomic_load_explicit(&serviceInstance, memory_order_acquire);
	if (service && key && value)
		service->setProperty(key, value);
}

void SharpScalerPlugin::publishNumber(const char *key, uint64_t value) const {
	auto *service = atomic_load_explicit(&serviceInstance, memory_order_acquire);
	if (service && key)
		service->setProperty(key, value, 64);
}

void SharpScalerPlugin::syncCachedProperties() const {
	if (cachedConfig[0] != '\0')
		publishString("SS_Config", cachedConfig);
	if (cachedIntelFb[0] != '\0')
		publishString("SS_IntelFb", cachedIntelFb);
	if (cachedIOGfx[0] != '\0')
		publishString("SS_IOGfx", cachedIOGfx);
	if (cachedCapabilities[0] != '\0')
		publishString("SS_Capabilities", cachedCapabilities);
}

void SharpScalerPlugin::updateConfigSummary() {
	const auto curFilter = static_cast<FilterMode>(atomic_load_explicit(&filterMode, memory_order_acquire));
	const auto curGeom   = static_cast<GeometryMode>(atomic_load_explicit(&geometryMode, memory_order_acquire));
	const bool curHq     = atomic_load_explicit(&forceHqMode, memory_order_acquire);
	const bool curDry    = atomic_load_explicit(&dryRun, memory_order_acquire);
	const bool writesActive = !curDry &&
		(curFilter != FilterMode::Passthrough || curHq || curGeom != GeometryMode::Fullscreen);

	snprintf(cachedConfig, sizeof(cachedConfig),
		"mode=%s filter=%s(%u) geom=%s(%u) hq=%d dryRun=%d logRegs=%d debug=%d kernel=%d.%d",
		writesActive ? "ACTIVE-WRITE" : "READ-ONLY",
		filterModeName(curFilter),
		static_cast<uint32_t>(curFilter),
		geometryModeName(curGeom),
		static_cast<uint32_t>(curGeom),
		curHq ? 1 : 0,
		curDry ? 1 : 0,
		logRegisters ? 1 : 0,
		ADDPR(debugEnabled) ? 1 : 0,
		getKernelVersion(),
		getKernelMinorVersion());

	SYSLOG("ss", "config: %s", cachedConfig);
	syncCachedProperties();
}

void SharpScalerPlugin::parseBootArgs() {
	uint32_t rawMode = static_cast<uint32_t>(FilterMode::Passthrough);
	bool hasFilterArg = PE_parse_boot_argn("ssfilter", &rawMode, sizeof(rawMode));
	if (!hasFilterArg)
		hasFilterArg = PE_parse_boot_argn("ssmode", &rawMode, sizeof(rawMode));

	if (hasFilterArg) {
		if (rawMode <= static_cast<uint32_t>(FilterMode::Nearest)) {
			atomic_store_explicit(&filterMode, rawMode, memory_order_release);
		} else {
			SYSLOG("ss", "invalid ssfilter/ssmode value %u, falling back to passthrough (0)", rawMode);
			atomic_store_explicit(&filterMode, static_cast<uint32_t>(FilterMode::Passthrough), memory_order_release);
		}
	}

	uint32_t rawGeom = static_cast<uint32_t>(GeometryMode::Fullscreen);
	if (PE_parse_boot_argn("ssgeom", &rawGeom, sizeof(rawGeom))) {
		if (rawGeom <= static_cast<uint32_t>(GeometryMode::IntegerScale))
			atomic_store_explicit(&geometryMode, rawGeom, memory_order_release);
	}

	atomic_store_explicit(&forceHqMode, checkKernelArgument("-sshq"), memory_order_release);
	atomic_store_explicit(&dryRun, checkKernelArgument("-ssdryrun"), memory_order_release);
	logRegisters = checkKernelArgument("-sslogregs");

	updateConfigSummary();
}

void SharpScalerPlugin::init() {
	// Defense-in-depth kill-switch check (Lilu plugin_start.cpp also blocks startup on -ssoff).
	if (isKillSwitchActive()) {
		atomic_store_explicit(&disabled, true, memory_order_release);
		SYSLOG("ss", "kill-switch active (-ssoff/-liluoff): skipping all hooks and MMIO access");
		return;
	}

	bool expected = false;
	if (!atomic_compare_exchange_strong_explicit(&initialized, &expected, true, memory_order_acq_rel, memory_order_acquire)) {
		DBGLOG("ss", "init() already called, skipping");
		return;
	}

	callbackInstance = this;
	parseBootArgs();

	DBGLOG("ss", "registering onKextLoadForce for %zu target kexts (KBL/CFL/ICL framebuffer + IOGraphicsFamily)", arrsize(kextList));
	lilu.onKextLoadForce(kextList, arrsize(kextList), onKextLoad, this);
}

void SharpScalerPlugin::deinit() {
	atomic_store_explicit(&disabled, true, memory_order_release);

	bool expected = true;
	if (!atomic_compare_exchange_strong_explicit(&initialized, &expected, false, memory_order_acq_rel, memory_order_acquire))
		return;

	DBGLOG("ss", "deinit()");
	if (controllerNotifier) {
		controllerNotifier->remove();
		controllerNotifier = nullptr;
	}
	atomic_store_explicit(&lastController, nullptr, memory_order_release);
	atomic_store_explicit(&serviceInstance, nullptr, memory_order_release);
	callbackInstance = nullptr;
}

IOReturn SharpScalerPlugin::applyRuntimeOverride(bool hasFilter, uint32_t rawFilter, bool hasHq, bool hqEnabled, bool hasGeom, uint32_t rawGeom) {
	if (atomic_load_explicit(&disabled, memory_order_acquire))
		return kIOReturnNotPermitted;

	if (hasFilter) {
		if (rawFilter > static_cast<uint32_t>(FilterMode::Nearest))
			return kIOReturnBadArgument;
		if (rawFilter == static_cast<uint32_t>(FilterMode::Nearest) && !supportsProgrammedCoefficients())
			return kIOReturnUnsupported;
	}

	if (hasGeom && rawGeom > static_cast<uint32_t>(GeometryMode::IntegerScale))
		return kIOReturnBadArgument;

	if (hasFilter)
		atomic_store_explicit(&filterMode, rawFilter, memory_order_release);
	if (hasHq)
		atomic_store_explicit(&forceHqMode, hqEnabled, memory_order_release);
	if (hasGeom)
		atomic_store_explicit(&geometryMode, rawGeom, memory_order_release);

	// Explicit user request from control app overrides dry-run so live A/B testing works immediately.
	atomic_store_explicit(&dryRun, false, memory_order_release);
	updateConfigSummary();

	void *ctrl = atomic_load_explicit(&lastController, memory_order_acquire);
	if (!ctrl || !fnReadRegister32 || !fnWriteRegister32)
		return kIOReturnNotReady;

	applyScalerState(ctrl, "runtime-ctl", false);
	dumpScalerHardwareState(ctrl, "runtime-ctl");
	return kIOReturnSuccess;
}

void SharpScalerPlugin::onKextLoad(void *user, KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size) {
	auto *self = static_cast<SharpScalerPlugin *>(user);
	if (!self || atomic_load_explicit(&self->disabled, memory_order_acquire))
		return;

	self->processKext(patcher, id, slide, size);
}

bool SharpScalerPlugin::onControllerMatched(void *target, void *refCon, IOService *newService, IONotifier *notifier) {
	(void)refCon;
	(void)notifier;

	auto *self = static_cast<SharpScalerPlugin *>(target);
	if (!self || !newService || atomic_load_explicit(&self->disabled, memory_order_acquire))
		return true;

	atomic_store_explicit(&self->lastController, newService, memory_order_release);
	self->syncCachedProperties();
	self->applyScalerState(newService, "controller-matched", true);
	self->dumpScalerHardwareState(newService, "controller-matched");
	return true;
}

mach_vm_address_t SharpScalerPlugin::safeSolveSymbol(KernelPatcher &patcher, size_t id, const char *symbol, mach_vm_address_t slide, size_t size) {
	auto addr = patcher.solveSymbol(id, symbol, slide, size);
	if (!addr) {
		DBGLOG("ss", "symbol not found: %s (err=%d)", symbol, static_cast<int>(patcher.getError()));
		patcher.clearError();
		return 0;
	}

	DBGLOG("ss", "resolved symbol %s @ " PRIKADDR, symbol, CASTKADDR(addr));
	return addr;
}

void SharpScalerPlugin::processKext(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size) {
	if (atomic_load_explicit(&disabled, memory_order_acquire))
		return;

	if (id == kextList[KextIntelSKLFb].loadIndex) {
		hookIntelFramebuffer(patcher, id, slide, size, FramebufferGen::Skylake);
		return;
	}

	if (id == kextList[KextIntelKBLFb].loadIndex) {
		hookIntelFramebuffer(patcher, id, slide, size, FramebufferGen::KabyLake);
		return;
	}

	if (id == kextList[KextIntelCFLFb].loadIndex) {
		hookIntelFramebuffer(patcher, id, slide, size, FramebufferGen::CoffeeLake);
		return;
	}

	if (id == kextList[KextIntelICLFb].loadIndex) {
		hookIntelFramebuffer(patcher, id, slide, size, FramebufferGen::IceLake);
		return;
	}

	if (id == kextList[KextIOGraphics].loadIndex) {
		hookIOGraphics(patcher, id, slide, size);
		return;
	}
}

void SharpScalerPlugin::hookIntelFramebuffer(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size, FramebufferGen gen) {
	bool expected = false;
	if (!atomic_compare_exchange_strong_explicit(&intelHooked, &expected, true, memory_order_acq_rel, memory_order_acquire)) {
		DBGLOG("ss", "Intel framebuffer already hooked (%s), ignoring duplicate load for %s",
			framebufferGenName(detectedGen), framebufferGenName(gen));
		return;
	}

	detectedGen = gen;
	SYSLOG("ss", "detected framebuffer kext: %s (id=%zu, slide=" PRIKADDR ", size=0x%zx)",
		framebufferGenName(gen), id, CASTKADDR(slide), size);

	// Resolve ReadRegister32 and WriteRegister32 by symbol ONLY (never route them —
	// WhateverGreen already routes both with short jumps, so direct calls avoid Lilu multiroute panics).
	fnReadRegister32  = safeSolveSymbol(patcher, id, kSymReadRegister32, slide, size);
	fnWriteRegister32 = safeSolveSymbol(patcher, id, kSymWriteRegister32, slide, size);
	const bool hasSetMode = safeSolveSymbol(patcher, id, kSymIntelSetMode, slide, size) != 0;
	const bool hasHwSet   = safeSolveSymbol(patcher, id, kSymIntelHwSetMode, slide, size) != 0;

	bool hookedSetMode = false;
	if (hasSetMode) {
		KernelPatcher::RouteRequest req(kSymIntelSetMode, wrapIntelSetDisplayMode, orgIntelSetDisplayMode);
		if (patcher.routeMultipleLong(id, &req, 1, slide, size)) {
			hookedSetMode = true;
			SYSLOG("ss", "hooked AppleIntelFramebuffer::setDisplayMode");
		} else {
			SYSLOG("ss", "failed to route AppleIntelFramebuffer::setDisplayMode (err=%d)", static_cast<int>(patcher.getError()));
			patcher.clearError();
		}
	}

	snprintf(cachedIntelFb, sizeof(cachedIntelFb),
		"%s | ReadReg32=%d(direct) WriteReg32=%d(direct) IntelSetMode=%d(hooked=%d) hwSetMode=%d",
		framebufferGenName(gen),
		fnReadRegister32 ? 1 : 0,
		fnWriteRegister32 ? 1 : 0,
		hasSetMode ? 1 : 0,
		hookedSetMode ? 1 : 0,
		hasHwSet ? 1 : 0);

	const char *genTag = "unknown";
	switch (gen) {
		case FramebufferGen::Skylake:    genTag = "gen9-skl"; break;
		case FramebufferGen::KabyLake:   genTag = "gen9.5-kbl"; break;
		case FramebufferGen::CoffeeLake: genTag = "gen9.5-cfl"; break;
		case FramebufferGen::IceLake:    genTag = "gen11-icl"; break;
		default: break;
	}

	snprintf(cachedCapabilities, sizeof(cachedCapabilities),
		"gen=%s programmedCoef=%d hqMode=%d geometryControl=1 multiPipe=1",
		genTag,
		supportsProgrammedCoefficients() ? 1 : 0,
		gen == FramebufferGen::IceLake ? 0 : 1);

	SYSLOG("ss", "intelFb: %s", cachedIntelFb);
	SYSLOG("ss", "capabilities: %s", cachedCapabilities);
	syncCachedProperties();

	if (fnReadRegister32 && !controllerNotifier) {
		if (auto *matching = IOService::serviceMatching("AppleIntelFramebufferController")) {
			controllerNotifier = IOService::addMatchingNotification(
				gIOMatchedNotification, matching, onControllerMatched, this);
			matching->release();
		}
	}

	patcher.clearError();
}

void SharpScalerPlugin::hookIOGraphics(KernelPatcher &patcher, size_t id, mach_vm_address_t slide, size_t size) {
	bool expected = false;
	if (!atomic_compare_exchange_strong_explicit(&iogfxHooked, &expected, true, memory_order_acq_rel, memory_order_acquire))
		return;

	DBGLOG("ss", "detected IOGraphicsFamily (id=%zu, slide=" PRIKADDR ", size=0x%zx)",
		id, CASTKADDR(slide), size);

	const bool hasSetMode = safeSolveSymbol(patcher, id, kSymIOFBSetMode, slide, size) != 0;
	const bool hasDeliver = safeSolveSymbol(patcher, id, kSymIOFBDeliverNotif, slide, size) != 0;

	bool hookedSetMode = false;
	if (hasSetMode) {
		KernelPatcher::RouteRequest req(kSymIOFBSetMode, wrapIOFBSetDisplayMode, orgIOFBSetDisplayMode);
		if (patcher.routeMultipleLong(id, &req, 1, slide, size)) {
			hookedSetMode = true;
			SYSLOG("ss", "hooked IOFramebuffer::setDisplayMode");
		} else {
			SYSLOG("ss", "failed to route IOFramebuffer::setDisplayMode (err=%d)", static_cast<int>(patcher.getError()));
			patcher.clearError();
		}
	}

	bool hookedDeliver = false;
	if (hasDeliver) {
		KernelPatcher::RouteRequest req(kSymIOFBDeliverNotif, wrapDeliverNotification, orgDeliverNotification);
		if (patcher.routeMultipleLong(id, &req, 1, slide, size)) {
			hookedDeliver = true;
			SYSLOG("ss", "hooked IOFramebuffer::deliverFramebufferNotification");
		} else {
			SYSLOG("ss", "failed to route IOFramebuffer::deliverFramebufferNotification (err=%d)", static_cast<int>(patcher.getError()));
			patcher.clearError();
		}
	}

	snprintf(cachedIOGfx, sizeof(cachedIOGfx),
		"IOGraphicsFamily | setDisplayMode=%d(hooked=%d) deliverNotif=%d(hooked=%d)",
		hasSetMode ? 1 : 0,
		hookedSetMode ? 1 : 0,
		hasDeliver ? 1 : 0,
		hookedDeliver ? 1 : 0);

	SYSLOG("ss", "iogfx: %s", cachedIOGfx);
	syncCachedProperties();

	patcher.clearError();
}

void *SharpScalerPlugin::resolveControllerFromFramebuffer(IOFramebuffer *framebuffer) {
	if (!framebuffer)
		return nullptr;

	if (!framebuffer->metaCast("AppleIntelFramebuffer"))
		return nullptr;

	auto *provider = framebuffer->getProvider();
	if (!provider)
		return nullptr;

	if (provider->metaCast("AppleIntelFramebufferController"))
		return provider;

	auto *iter = provider->getChildIterator(gIOServicePlane);
	if (!iter)
		return nullptr;

	void *controller = nullptr;
	while (auto *entry = OSDynamicCast(IORegistryEntry, iter->getNextObject())) {
		if (entry->metaCast("AppleIntelFramebufferController")) {
			controller = entry;
			break;
		}
	}

	iter->release();
	return controller;
}

uint32_t SharpScalerPlugin::computeTargetPsCtrl(uint32_t currentCtrl) const {
	uint32_t next = currentCtrl;
	const auto curFilter = static_cast<FilterMode>(atomic_load_explicit(&filterMode, memory_order_acquire));
	const bool curHq     = atomic_load_explicit(&forceHqMode, memory_order_acquire);

	switch (curFilter) {
		case FilterMode::Medium:
			next = (next & ~IntelScaler::kPsFilterMask) | IntelScaler::kPsFilterMedium;
			break;
		case FilterMode::EdgeEnhance:
			next = (next & ~IntelScaler::kPsFilterMask) | IntelScaler::kPsFilterEdgeEnhance;
			break;
		case FilterMode::Bilinear:
			next = (next & ~IntelScaler::kPsFilterMask) | IntelScaler::kPsFilterBilinear;
			break;
		case FilterMode::Nearest:
			if (supportsProgrammedCoefficients())
				next = (next & ~IntelScaler::kPsFilterMask) | IntelScaler::kPsFilterProgrammed;
			break;
		case FilterMode::Passthrough:
		default:
			break;
	}

	if (detectedGen != FramebufferGen::IceLake) {
		if (curHq)
			next = (next & ~IntelScaler::kPsScalerModeMask) | IntelScaler::kPsScalerModeHq;
		else
			next = (next & ~IntelScaler::kPsScalerModeMask) | IntelScaler::kPsScalerModeDyn;
	}

	return next;
}

void SharpScalerPlugin::computeTargetWindow(size_t scalerIdx, uint32_t srcW, uint32_t srcH, uint32_t currentPos, uint32_t currentSz, uint32_t &outPos, uint32_t &outSz) {
	const auto curGeom = static_cast<GeometryMode>(atomic_load_explicit(&geometryMode, memory_order_acquire));

	const uint32_t basePos = (savedPanelSz[scalerIdx] != 0) ? savedPanelPos[scalerIdx] : currentPos;
	const uint32_t baseSz  = (savedPanelSz[scalerIdx] != 0) ? savedPanelSz[scalerIdx]  : currentSz;

	if (curGeom == GeometryMode::Fullscreen || srcW == 0 || srcH == 0) {
		outPos = basePos;
		outSz  = baseSz;
		return;
	}

	const uint32_t panelX = (basePos >> 16) & 0x1FFFU;
	const uint32_t panelY = basePos & 0x1FFFU;
	const uint32_t panelW = (baseSz >> 16) & 0x1FFFU;
	const uint32_t panelH = baseSz & 0x1FFFU;

	if (panelW < srcW || panelH < srcH) {
		outPos = basePos;
		outSz  = baseSz;
		return;
	}

	uint32_t scale = 1;
	if (curGeom == GeometryMode::IntegerScale) {
		const uint32_t sx = panelW / srcW;
		const uint32_t sy = panelH / srcH;
		scale = (sx < sy) ? sx : sy;
		if (scale < 1)
			scale = 1;
	}

	const uint32_t targetW = srcW * scale;
	const uint32_t targetH = srcH * scale;
	const uint32_t targetX = panelX + ((panelW - targetW) / 2U);
	const uint32_t targetY = panelY + ((panelH - targetH) / 2U);

	outPos = ((targetX & 0x1FFFU) << 16) | (targetY & 0x1FFFU);
	outSz  = ((targetW & 0x1FFFU) << 16) | (targetH & 0x1FFFU);
}

void SharpScalerPlugin::avoidVBlankEvadeWindow(void *controller, uint8_t pipe, uint32_t activeHeight) const {
	if (!controller || !fnReadRegister32 || pipe >= IntelScaler::kPipeCount || activeHeight < 120)
		return;

	auto readReg = reinterpret_cast<t_ReadRegister32>(fnReadRegister32);
	const uint32_t pipeConf = readReg(controller, IntelScaler::kPipeConf[pipe]);
	if ((pipeConf & IntelScaler::kPipeConfEnable) == 0)
		return;

	// Bounded vblank evasion (~1ms max): avoid splitting the PS_CTRL/PS_WIN_POS/PS_WIN_SZ
	// sequence across the very end of active scanout where double-buffered registers latch.
	const uint32_t dangerStart = (activeHeight > 16) ? (activeHeight - 16) : 0;
	const uint32_t dangerEnd   = activeHeight + 4;

	for (uint32_t tries = 0; tries < 40; ++tries) {
		const uint32_t dsl = readReg(controller, IntelScaler::kPipeDsl[pipe]) & 0x1FFFU;
		if (dsl < dangerStart || dsl > dangerEnd)
			break;
		IODelay(25);
	}
}

void SharpScalerPlugin::programNearestCoefficients(void *controller, uint32_t psCtrlOffset) const {
	if (!supportsProgrammedCoefficients() || !controller || !fnWriteRegister32)
		return;

	auto writeReg = reinterpret_cast<t_WriteRegister32>(fnWriteRegister32);
	const uint32_t totalCoefs = IntelScaler::kPsCoefNumPhases * IntelScaler::kPsCoefNumTaps;

	const uint32_t setIndexRegs[2] = {
		psCtrlOffset + IntelScaler::kPsCoefSet0IndexOffset,
		psCtrlOffset + IntelScaler::kPsCoefSet1IndexOffset
	};
	const uint32_t setDataRegs[2] = {
		psCtrlOffset + IntelScaler::kPsCoefSet0DataOffset,
		psCtrlOffset + IntelScaler::kPsCoefSet1DataOffset
	};

	for (size_t set = 0; set < 2; ++set) {
		writeReg(controller, setIndexRegs[set], IntelScaler::kPsCoefIndexAutoInc);
		for (uint32_t i = 0; i < totalCoefs; i += 2) {
			uint32_t packed = IntelScaler::nearestCoefForIndex(i);
			if (i + 1 < totalCoefs)
				packed |= static_cast<uint32_t>(IntelScaler::nearestCoefForIndex(i + 1)) << 16;
			writeReg(controller, setDataRegs[set], packed);
		}
	}
}

bool SharpScalerPlugin::applyScalerState(void *controller, const char *context, bool captureOriginalPanelWindow) {
	if (atomic_load_explicit(&disabled, memory_order_acquire))
		return false;

	const auto curFilter = static_cast<FilterMode>(atomic_load_explicit(&filterMode, memory_order_acquire));
	const auto curGeom   = static_cast<GeometryMode>(atomic_load_explicit(&geometryMode, memory_order_acquire));
	const bool curHq     = atomic_load_explicit(&forceHqMode, memory_order_acquire);
	const bool curDry    = atomic_load_explicit(&dryRun, memory_order_acquire);

	if (curDry || (curFilter == FilterMode::Passthrough && !curHq && curGeom == GeometryMode::Fullscreen))
		return false;

	if (!controller || !fnReadRegister32 || !fnWriteRegister32)
		return false;

	bool expected = false;
	if (!atomic_compare_exchange_strong_explicit(&inScalerOp, &expected, true, memory_order_acq_rel, memory_order_acquire))
		return false;

	auto readReg  = reinterpret_cast<t_ReadRegister32>(fnReadRegister32);
	auto writeReg = reinterpret_cast<t_WriteRegister32>(fnWriteRegister32);

	char appliedBuf[384] {};
	size_t appliedOff = 0;
	bool modifiedAny = false;

	for (size_t i = 0; i < arrsize(IntelScaler::kScalerRegs); ++i) {
		const auto &s = IntelScaler::kScalerRegs[i];
		const uint32_t origCtrl = readReg(controller, s.ctrl);
		if (origCtrl == 0xFFFFFFFFU)
			continue;

		// Only touch active Pipe Scalers (Panel Fitter: en == 1, binding == 0).
		const bool enabled = (origCtrl & IntelScaler::kPsScalerEn) != 0;
		const bool isPipeScaler = (origCtrl & IntelScaler::kPsBindingMask) == IntelScaler::kPsBindingPipe;
		if (!enabled || !isPipeScaler)
			continue;

		const uint32_t origPos = readReg(controller, s.winPos);
		const uint32_t origSz  = readReg(controller, s.winSz);
		if (origSz == 0 || origSz == 0xFFFFFFFFU)
			continue;

		// Record full native panel window on fresh modeset (or first time seeing this scaler).
		if (captureOriginalPanelWindow || savedPanelSz[i] == 0) {
			savedPanelPos[i] = origPos;
			savedPanelSz[i]  = origSz;
		}

		// Read corresponding pipe source dimensions for geometry calculations.
		uint32_t srcW = 0;
		uint32_t srcH = 0;
		if (s.pipe < IntelScaler::kPipeCount) {
			const uint32_t srcSz = readReg(controller, IntelScaler::kPipeSrcSz[s.pipe]);
			if (srcSz != 0 && srcSz != 0xFFFFFFFFU) {
				srcW = ((srcSz >> 16) & 0x1FFFU) + 1;
				srcH = (srcSz & 0x1FFFU) + 1;
			}
		}

		const uint32_t targetCtrl = computeTargetPsCtrl(origCtrl);
		uint32_t targetPos = origPos;
		uint32_t targetSz  = origSz;
		computeTargetWindow(i, srcW, srcH, origPos, origSz, targetPos, targetSz);

		const bool needsCoefProgram = (curFilter == FilterMode::Nearest) && supportsProgrammedCoefficients();
		if (targetCtrl == origCtrl && targetPos == origPos && targetSz == origSz && !needsCoefProgram)
			continue;

		if (needsCoefProgram)
			programNearestCoefficients(controller, s.ctrl);

		// Evade VBlank boundary so PS_CTRL, PS_WIN_POS, and PS_WIN_SZ latch atomically in the same frame.
		const uint32_t panelH = (savedPanelSz[i] != 0) ? (savedPanelSz[i] & 0x1FFFU) : (origSz & 0x1FFFU);
		avoidVBlankEvadeWindow(controller, s.pipe, panelH);

		// Full Intel PRM Pipe Scaler programming sequence:
		//   1. PS_CTRL
		//   2. PS_WIN_POS
		//   3. PS_WIN_SZ (double-buffer arming write, latched on next VBlank)
		writeReg(controller, s.ctrl, targetCtrl);
		writeReg(controller, s.winPos, targetPos);
		writeReg(controller, s.winSz, targetSz);

		const uint32_t readBackCtrl = readReg(controller, s.ctrl);
		const uint32_t readBackSz   = readReg(controller, s.winSz);
		modifiedAny = true;

		SYSLOG("ss", "[%s] Applied %s: ctrl 0x%08x->0x%08x(rb=0x%08x) pos=0x%08x sz=0x%08x(rb=0x%08x) [%s/%s/%s]",
			context,
			s.name,
			origCtrl,
			targetCtrl,
			readBackCtrl,
			targetPos,
			targetSz,
			readBackSz,
			IntelScaler::scalerModeName(readBackCtrl),
			IntelScaler::filterName(readBackCtrl),
			geometryModeName(curGeom));

		if (appliedOff < sizeof(appliedBuf)) {
			int n = snprintf(appliedBuf + appliedOff, sizeof(appliedBuf) - appliedOff,
				"%s%s ctrl=0x%08x->0x%08x(rb=0x%08x) pos=0x%08x sz=0x%08x (%s/%s/%s)",
				appliedOff ? " ; " : "",
				s.name,
				origCtrl,
				targetCtrl,
				readBackCtrl,
				targetPos,
				targetSz,
				IntelScaler::scalerModeName(readBackCtrl),
				IntelScaler::filterName(readBackCtrl),
				geometryModeName(curGeom));
			if (n > 0)
				appliedOff += static_cast<size_t>(n);
		}
	}

	if (modifiedAny) {
		uint64_t count = atomic_fetch_add_explicit(&applyCount, 1, memory_order_relaxed) + 1;
		syncCachedProperties();
		publishString("SS_Applied", appliedBuf);
		publishString("SS_AppliedContext", context);
		publishNumber("SS_ApplyCount", count);
	}

	atomic_store_explicit(&inScalerOp, false, memory_order_release);
	return modifiedAny;
}

void SharpScalerPlugin::recordDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth, IOReturn ret, const char *source) {
	if (!framebuffer)
		return;

	uint64_t count = atomic_fetch_add_explicit(&modeChangeCount, 1, memory_order_relaxed) + 1;
	char buf[320] {};

	IODisplayModeInformation info {};
	IOReturn infoRet = framebuffer->getInformationForDisplayMode(displayMode, &info);
	if (infoRet == kIOReturnSuccess) {
		const bool isScaled = (info.flags & kDisplayModeStretchedFlag) != 0;
		const bool isNative = (info.flags & kDisplayModeNativeFlag) != 0;
		const uint32_t hz = static_cast<uint32_t>(info.refreshRate >> 16);

		snprintf(buf, sizeof(buf),
			"[%s #%llu] %s mode=0x%x depth=%d ret=0x%x | res=%ux%u@%uHz flags=0x%x native=%d stretched=%d",
			source,
			static_cast<unsigned long long>(count),
			safeString(framebuffer->getName()),
			static_cast<uint32_t>(displayMode),
			static_cast<int>(depth),
			static_cast<uint32_t>(ret),
			static_cast<uint32_t>(info.nominalWidth),
			static_cast<uint32_t>(info.nominalHeight),
			hz,
			static_cast<uint32_t>(info.flags),
			isNative ? 1 : 0,
			isScaled ? 1 : 0);
	} else {
		snprintf(buf, sizeof(buf),
			"[%s #%llu] %s mode=0x%x depth=%d ret=0x%x (infoErr=0x%x)",
			source,
			static_cast<unsigned long long>(count),
			safeString(framebuffer->getName()),
			static_cast<uint32_t>(displayMode),
			static_cast<int>(depth),
			static_cast<uint32_t>(ret),
			static_cast<uint32_t>(infoRet));
	}

	SYSLOG("ss", "%s", buf);
	syncCachedProperties();
	publishString("SS_LastMode", buf);
	publishNumber("SS_ModeChangeCount", count);
}

void SharpScalerPlugin::dumpScalerHardwareState(void *controller, const char *context) {
	if (atomic_load_explicit(&disabled, memory_order_acquire))
		return;

	if (!controller || !fnReadRegister32) {
		SYSLOG("ss", "[%s] scaler snapshot skipped (controller=%p, fnReadRegister32=%d)",
			context, controller, fnReadRegister32 ? 1 : 0);
		return;
	}

	bool expected = false;
	if (!atomic_compare_exchange_strong_explicit(&inScalerOp, &expected, true, memory_order_acq_rel, memory_order_acquire))
		return;

	auto readReg = reinterpret_cast<t_ReadRegister32>(fnReadRegister32);
	uint64_t seq = atomic_fetch_add_explicit(&snapshotCount, 1, memory_order_relaxed) + 1;

	SYSLOG("ss", "=== [%s #%llu] MMIO Scaler Snapshot (%s) ===",
		context, static_cast<unsigned long long>(seq), framebufferGenName(detectedGen));

	// 1. Pipe source sizes
	char pipeBuf[256] {};
	size_t pipeOff = 0;
	for (size_t p = 0; p < IntelScaler::kPipeCount; ++p) {
		const uint32_t regOff = IntelScaler::kPipeSrcSz[p];
		const uint32_t srcSz = readReg(controller, regOff);
		if (srcSz == 0 || srcSz == 0xFFFFFFFFU)
			continue;

		const uint32_t srcW = ((srcSz >> 16) & 0x1FFFU) + 1;
		const uint32_t srcH = (srcSz & 0x1FFFU) + 1;
		SYSLOG("ss", "  PIPE_SRCSZ_%c (0x%05x) = 0x%08x -> src=%ux%u",
			static_cast<char>('A' + p), regOff, srcSz, srcW, srcH);

		if (pipeOff < sizeof(pipeBuf)) {
			int n = snprintf(pipeBuf + pipeOff, sizeof(pipeBuf) - pipeOff, "%s%c(0x%05x)=0x%08x[%ux%u]",
				pipeOff ? " | " : "", static_cast<char>('A' + p), regOff, srcSz, srcW, srcH);
			if (n > 0)
				pipeOff += static_cast<size_t>(n);
		}
	}
	if (pipeOff == 0)
		snprintf(pipeBuf, sizeof(pipeBuf), "(none active)");

	// 2. Gen9 / Gen9.5 / Gen11 Pipe Scalers
	char ps1aBuf[320] {};
	char psOtherBuf[512] {};
	size_t psOtherOff = 0;

	for (size_t i = 0; i < arrsize(IntelScaler::kScalerRegs); ++i) {
		const auto &s = IntelScaler::kScalerRegs[i];
		const uint32_t ctrl = readReg(controller, s.ctrl);
		if (ctrl == 0xFFFFFFFFU)
			continue;

		const bool isPrimaryA = (s.ctrl == IntelScaler::kPsCtrl1A);
		const bool en = (ctrl & IntelScaler::kPsScalerEn) != 0;
		if (!isPrimaryA && !en && !logRegisters && !ADDPR(debugEnabled))
			continue;

		const uint32_t pos = readReg(controller, s.winPos);
		const uint32_t sz  = readReg(controller, s.winSz);

		const uint32_t modeRaw    = (ctrl & IntelScaler::kPsScalerModeMask) >> IntelScaler::kPsScalerModeShift;
		const uint32_t bindingRaw = (ctrl & IntelScaler::kPsBindingMask) >> IntelScaler::kPsBindingShift;
		const uint32_t filterRaw  = (ctrl & IntelScaler::kPsFilterMask) >> IntelScaler::kPsFilterShift;

		const uint32_t winX = (pos >> 16) & 0x1FFFU;
		const uint32_t winY = pos & 0x1FFFU;
		const uint32_t winW = (sz >> 16) & 0x1FFFU;
		const uint32_t winH = sz & 0x1FFFU;

		char line[256] {};
		snprintf(line, sizeof(line),
			"%s CTRL(0x%05x)=0x%08x POS(0x%05x)=0x%08x SZ(0x%05x)=0x%08x | en=%d bind=%u(%s) mode=%u(%s) filter=%u(%s) win=(%u,%u %ux%u)",
			s.name,
			s.ctrl, ctrl,
			s.winPos, pos,
			s.winSz, sz,
			en ? 1 : 0,
			bindingRaw, bindingRaw == 0 ? "pipe-pf" : "plane",
			modeRaw, IntelScaler::scalerModeName(ctrl),
			filterRaw, IntelScaler::filterName(ctrl),
			winX, winY, winW, winH);

		SYSLOG("ss", "  %s", line);

		if (isPrimaryA) {
			snprintf(ps1aBuf, sizeof(ps1aBuf), "%s", line);
		} else if (psOtherOff < sizeof(psOtherBuf)) {
			int n = snprintf(psOtherBuf + psOtherOff, sizeof(psOtherBuf) - psOtherOff, "%s%s",
				psOtherOff ? " ; " : "", line);
			if (n > 0)
				psOtherOff += static_cast<size_t>(n);
		}
	}
	if (ps1aBuf[0] == '\0')
		snprintf(ps1aBuf, sizeof(ps1aBuf), "(unreadable)");
	if (psOtherOff == 0)
		snprintf(psOtherBuf, sizeof(psOtherBuf), "(none active)");

	// 3. Legacy PF_CTL
	char pfBuf[256] {};
	size_t pfOff = 0;
	for (size_t p = 0; p < IntelScaler::kPipeCount; ++p) {
		const uint32_t regOff = IntelScaler::kLegacyPfCtl[p];
		const uint32_t pfVal = readReg(controller, regOff);
		if (pfVal == 0xFFFFFFFFU)
			continue;

		if (p != 0 && pfVal == 0 && !logRegisters)
			continue;

		const bool pfEn = (pfVal & IntelScaler::kLegacyPfEnable) != 0;
		const uint32_t pfFilterRaw = (pfVal & IntelScaler::kLegacyPfFilterMask) >> IntelScaler::kLegacyPfFilterShift;
		SYSLOG("ss", "  PF_CTL_%c (0x%05x) = 0x%08x | en=%d filter=%u(%s)",
			static_cast<char>('A' + p), regOff, pfVal, pfEn ? 1 : 0, pfFilterRaw, IntelScaler::legacyPfFilterName(pfVal));

		if (pfOff < sizeof(pfBuf)) {
			int n = snprintf(pfBuf + pfOff, sizeof(pfBuf) - pfOff, "%s%c(0x%05x)=0x%08x[en=%d,%s]",
				pfOff ? " | " : "", static_cast<char>('A' + p), regOff, pfVal, pfEn ? 1 : 0, IntelScaler::legacyPfFilterName(pfVal));
			if (n > 0)
				pfOff += static_cast<size_t>(n);
		}
	}
	if (pfOff == 0)
		snprintf(pfBuf, sizeof(pfBuf), "(none)");

	syncCachedProperties();
	publishString("SS_SnapshotContext", context);
	publishNumber("SS_SnapshotCount", seq);
	publishString("SS_PipeSrcSz", pipeBuf);
	publishString("SS_Ps1A", ps1aBuf);
	publishString("SS_PsOther", psOtherBuf);
	publishString("SS_PfCtl", pfBuf);

	atomic_store_explicit(&inScalerOp, false, memory_order_release);
}

IOReturn SharpScalerPlugin::wrapIntelSetDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth) {
	auto *self = callbackInstance;
	if (!self || !self->orgIntelSetDisplayMode)
		return kIOReturnError;

	IOReturn ret = FunctionCast(wrapIntelSetDisplayMode, self->orgIntelSetDisplayMode)(framebuffer, displayMode, depth);

	if (!atomic_load_explicit(&self->disabled, memory_order_acquire) && framebuffer) {
		void *ctrl = atomic_load_explicit(&self->lastController, memory_order_acquire);
		if (!ctrl) {
			ctrl = resolveControllerFromFramebuffer(framebuffer);
			if (ctrl)
				atomic_store_explicit(&self->lastController, ctrl, memory_order_release);
		}

		self->recordDisplayMode(framebuffer, displayMode, depth, ret, "intel-setDisplayMode");
		if (ret == kIOReturnSuccess) {
			self->applyScalerState(ctrl, "intel-setDisplayMode", true);
			self->dumpScalerHardwareState(ctrl, "intel-setDisplayMode");
		}
	}

	return ret;
}

IOReturn SharpScalerPlugin::wrapIOFBSetDisplayMode(IOFramebuffer *framebuffer, IODisplayModeID displayMode, IOIndex depth) {
	auto *self = callbackInstance;
	if (!self || !self->orgIOFBSetDisplayMode)
		return kIOReturnError;

	IOReturn ret = FunctionCast(wrapIOFBSetDisplayMode, self->orgIOFBSetDisplayMode)(framebuffer, displayMode, depth);

	if (!atomic_load_explicit(&self->disabled, memory_order_acquire) && framebuffer && framebuffer->metaCast("AppleIntelFramebuffer")) {
		void *ctrl = atomic_load_explicit(&self->lastController, memory_order_acquire);
		if (!ctrl) {
			ctrl = resolveControllerFromFramebuffer(framebuffer);
			if (ctrl)
				atomic_store_explicit(&self->lastController, ctrl, memory_order_release);
		}

		self->recordDisplayMode(framebuffer, displayMode, depth, ret, "iogfx-setDisplayMode");
		if (ret == kIOReturnSuccess) {
			self->applyScalerState(ctrl, "iogfx-setDisplayMode", true);
			self->dumpScalerHardwareState(ctrl, "iogfx-setDisplayMode");
		}
	}

	return ret;
}

IOReturn SharpScalerPlugin::wrapDeliverNotification(IOFramebuffer *framebuffer, IOIndex event, void *info) {
	auto *self = callbackInstance;
	if (!self || !self->orgDeliverNotification)
		return kIOReturnError;

	IOReturn ret = FunctionCast(wrapDeliverNotification, self->orgDeliverNotification)(framebuffer, event, info);

	if (!atomic_load_explicit(&self->disabled, memory_order_acquire) &&
		framebuffer &&
		(event == kIOFBNotifyDisplayModeDidChange || event == kIOFBNotifyDidPowerOn) &&
		framebuffer->metaCast("AppleIntelFramebuffer")) {

		void *ctrl = atomic_load_explicit(&self->lastController, memory_order_acquire);
		if (!ctrl) {
			ctrl = resolveControllerFromFramebuffer(framebuffer);
			if (ctrl)
				atomic_store_explicit(&self->lastController, ctrl, memory_order_release);
		}

		const char *ctx = (event == kIOFBNotifyDisplayModeDidChange) ? "notify-modeDidChange" : "notify-didPowerOn";

		IODisplayModeID mode = 0;
		IOIndex depth = 0;
		IOReturn curRet = framebuffer->getCurrentDisplayMode(&mode, &depth);
		if (curRet == kIOReturnSuccess)
			self->recordDisplayMode(framebuffer, mode, depth, ret, ctx);

		self->applyScalerState(ctrl, ctx, false);
		self->dumpScalerHardwareState(ctrl, ctx);
	}

	return ret;
}
