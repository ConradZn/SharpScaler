//
//  kern_start.cpp
//  SharpScaler
//
//  Lilu plugin entry point, PluginConfiguration registration, and custom IOService
//  exposing safe whitelisted runtime filter & geometry switching via IOService::setProperties.
//

#include <Headers/plugin_start.hpp>
#include <Headers/kern_api.hpp>
#include <Headers/kern_version.hpp>
#include <libkern/c++/OSDictionary.h>
#include <libkern/c++/OSNumber.h>

#include "kern_plugin.hpp"

static const char *bootargOff[] {
	"-ssoff"
};

static const char *bootargDebug[] {
	"-ssdbg"
};

static const char *bootargBeta[] {
	"-ssbeta"
};

PluginConfiguration ADDPR(config) {
	xStringify(PRODUCT_NAME),
	parseModuleVersion(xStringify(MODULE_VERSION)),
	LiluAPI::AllowNormal,
	bootargOff,
	arrsize(bootargOff),
	bootargDebug,
	arrsize(bootargDebug),
	bootargBeta,
	arrsize(bootargBeta),
	KernelVersion::Ventura,
	KernelVersion::Tahoe,
	[]() {
		sharpScaler.init();
	}
};

#ifdef LILU_CUSTOM_IOKIT_INIT

class EXPORT PRODUCT_NAME : public IOService {
	OSDeclareDefaultStructors(PRODUCT_NAME)
public:
	IOService *probe(IOService *provider, SInt32 *score) override;
	bool start(IOService *provider) override;
	void stop(IOService *provider) override;
	IOReturn setProperties(OSObject *properties) override;
};

OSDefineMetaClassAndStructors(PRODUCT_NAME, IOService)

IOService *PRODUCT_NAME::probe(IOService *provider, SInt32 *score) {
	setProperty("VersionInfo", kextVersion);
	auto *service = IOService::probe(provider, score);
	return ADDPR(startSuccess) ? service : nullptr;
}

bool PRODUCT_NAME::start(IOService *provider) {
	if (!IOService::start(provider)) {
		SYSLOG("init", "failed to start parent IOService");
		return false;
	}

	if (!ADDPR(startSuccess))
		return false;

	sharpScaler.setServiceInstance(this);
	sharpScaler.onServiceAttached();
	registerService();
	return true;
}

void PRODUCT_NAME::stop(IOService *provider) {
	sharpScaler.setServiceInstance(nullptr);
	IOService::stop(provider);
}

IOReturn PRODUCT_NAME::setProperties(OSObject *properties) {
	auto *dict = OSDynamicCast(OSDictionary, properties);
	if (!dict)
		return kIOReturnBadArgument;

	bool hasFilter = false;
	uint32_t rawFilter = 0;
	if (auto *num = OSDynamicCast(OSNumber, dict->getObject("SS_SetFilter"))) {
		hasFilter = true;
		rawFilter = num->unsigned32BitValue();
	}

	bool hasHq = false;
	bool hqEnabled = false;
	if (auto *num = OSDynamicCast(OSNumber, dict->getObject("SS_SetHQ"))) {
		hasHq = true;
		hqEnabled = num->unsigned32BitValue() != 0;
	}

	bool hasGeom = false;
	uint32_t rawGeom = 0;
	if (auto *num = OSDynamicCast(OSNumber, dict->getObject("SS_SetGeometry"))) {
		hasGeom = true;
		rawGeom = num->unsigned32BitValue();
	}

	if (!hasFilter && !hasHq && !hasGeom)
		return kIOReturnBadArgument;

	return sharpScaler.applyRuntimeOverride(hasFilter, rawFilter, hasHq, hqEnabled, hasGeom, rawGeom);
}

#endif /* LILU_CUSTOM_IOKIT_INIT */
