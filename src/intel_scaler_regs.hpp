//
//  intel_scaler_regs.hpp
//  SharpScaler
//
//  Intel Gen9 / Gen9.5 (SKL / KBL / CFL - UHD 620) and Gen11 (ICL)
//  Pipe Scaler / Panel Fitter & Pipe timing MMIO definitions.
//

#ifndef intel_scaler_regs_hpp
#define intel_scaler_regs_hpp

#include <stdint.h>
#include <stddef.h>

namespace IntelScaler {

// Number of display pipes (Pipe A, B, C) and scalers per pipe (Pipe A/B: 2, Pipe C: 1)
static constexpr size_t kPipeCount = 3;
static constexpr size_t kMaxScalersPerPipe = 2;

// Pipe source image size registers: [31:16] = src_width - 1, [15:0] = src_height - 1
static constexpr uint32_t kPipeSrcSz[kPipeCount] = {
	0x6001C, // PIPE_SRCSZ_A
	0x6101C, // PIPE_SRCSZ_B
	0x6201C  // PIPE_SRCSZ_C
};

// Pipe scanline counter registers (bits [12:0] = current scanline)
static constexpr uint32_t kPipeDsl[kPipeCount] = {
	0x70000, // PIPE_DSL_A
	0x71000, // PIPE_DSL_B
	0x72000  // PIPE_DSL_C
};

// Pipe configuration registers (bit 31 = enabled, bit 30 = active state)
static constexpr uint32_t kPipeConf[kPipeCount] = {
	0x70008, // PIPECONF_A
	0x71008, // PIPECONF_B
	0x72008  // PIPECONF_C
};
static constexpr uint32_t kPipeConfEnable = (1U << 31);
static constexpr uint32_t kPipeConfState  = (1U << 30);

// Gen9 / Gen9.5 / Gen11 Pipe Scaler Control registers (PS_CTRL_1/2 for Pipe A/B/C)
static constexpr uint32_t kPsCtrl1A = 0x68180;
static constexpr uint32_t kPsCtrl2A = 0x68280;
static constexpr uint32_t kPsCtrl1B = 0x68980;
static constexpr uint32_t kPsCtrl2B = 0x68A80;
static constexpr uint32_t kPsCtrl1C = 0x69180;

// Pipe Scaler Window Position registers: [31:16] = xpos, [15:0] = ypos
static constexpr uint32_t kPsWinPos1A = 0x68170;
static constexpr uint32_t kPsWinPos2A = 0x68270;
static constexpr uint32_t kPsWinPos1B = 0x68970;
static constexpr uint32_t kPsWinPos2B = 0x68A70;
static constexpr uint32_t kPsWinPos1C = 0x69170;

// Pipe Scaler Window Size registers: [31:16] = xsize, [15:0] = ysize
static constexpr uint32_t kPsWinSz1A = 0x68174;
static constexpr uint32_t kPsWinSz2A = 0x68274;
static constexpr uint32_t kPsWinSz1B = 0x68974;
static constexpr uint32_t kPsWinSz2B = 0x68A74;
static constexpr uint32_t kPsWinSz1C = 0x69174;

// Gen10+ / Gen11 (GLK / ICL) Programmable Scaler Coefficient registers (Set 0 & Set 1)
// Offset from PS_CTRL: +0x18 (SET0_INDEX), +0x1C (SET0_DATA), +0x20 (SET1_INDEX), +0x24 (SET1_DATA)
static constexpr uint32_t kPsCoefSet0IndexOffset = 0x18;
static constexpr uint32_t kPsCoefSet0DataOffset  = 0x1C;
static constexpr uint32_t kPsCoefSet1IndexOffset = 0x20;
static constexpr uint32_t kPsCoefSet1DataOffset  = 0x24;
static constexpr uint32_t kPsCoefIndexAutoInc    = (1U << 10);

// Gen10+ / Gen11 nearest-neighbor 7-tap x 17-phase fixed-point weights (from Linux i915 skl_scaler.c)
static constexpr uint32_t kPsCoefNumPhases    = 17;
static constexpr uint32_t kPsCoefNumTaps      = 7;
static constexpr uint16_t kPsNearestCenterTap = 0x0800; // tap == 3
static constexpr uint16_t kPsNearestSideTap   = 0x3000; // tap != 3

// Legacy Ironlake-Broadwell Panel Fitter control registers (logged for reference)
static constexpr uint32_t kLegacyPfCtlA = 0x68080;
static constexpr uint32_t kLegacyPfCtlB = 0x68880;
static constexpr uint32_t kLegacyPfCtlC = 0x69080;

static constexpr uint32_t kLegacyPfCtl[kPipeCount] = {
	kLegacyPfCtlA,
	kLegacyPfCtlB,
	kLegacyPfCtlC
};

static constexpr uint32_t kLegacyPfEnable      = (1U << 31);
static constexpr uint32_t kLegacyPfFilterShift = 24;
static constexpr uint32_t kLegacyPfFilterMask  = (3U << kLegacyPfFilterShift);

struct ScalerRegSet {
	const char *name;
	uint8_t pipe;
	uint8_t scaler;
	uint32_t ctrl;
	uint32_t winPos;
	uint32_t winSz;
};

static constexpr ScalerRegSet kScalerRegs[] = {
	{ "PS_1A", 0, 1, kPsCtrl1A, kPsWinPos1A, kPsWinSz1A },
	{ "PS_2A", 0, 2, kPsCtrl2A, kPsWinPos2A, kPsWinSz2A },
	{ "PS_1B", 1, 1, kPsCtrl1B, kPsWinPos1B, kPsWinSz1B },
	{ "PS_2B", 1, 2, kPsCtrl2B, kPsWinPos2B, kPsWinSz2B },
	{ "PS_1C", 2, 1, kPsCtrl1C, kPsWinPos1C, kPsWinSz1C },
};

// PS_CTRL bitfields (Intel PRM Vol. 2c / SKL-KBL-CFL-ICL)
static constexpr uint32_t kPsScalerEn          = (1U << 31);

static constexpr uint32_t kPsScalerModeShift   = 28;
static constexpr uint32_t kPsScalerModeMask    = (3U << kPsScalerModeShift);
static constexpr uint32_t kPsScalerModeDyn     = (0U << kPsScalerModeShift); // Dynamic (Gen9/9.5) / Normal (Gen11)
static constexpr uint32_t kPsScalerModeHq      = (1U << kPsScalerModeShift); // High Quality 7x5 (Gen9/9.5)

static constexpr uint32_t kPsBindingShift      = 25;
static constexpr uint32_t kPsBindingMask       = (7U << kPsBindingShift);
static constexpr uint32_t kPsBindingPipe       = (0U << kPsBindingShift);    // Pipe scaler (Panel Fitter)

static constexpr uint32_t kPsFilterShift       = 23;
static constexpr uint32_t kPsFilterMask        = (3U << kPsFilterShift);
static constexpr uint32_t kPsFilterMedium      = (0U << kPsFilterShift);     // Medium 7x5 filter
static constexpr uint32_t kPsFilterProgrammed  = (1U << kPsFilterShift);     // Programmed coeff filter (Gen10+/ICL)
static constexpr uint32_t kPsFilterEdgeEnhance = (2U << kPsFilterShift);     // Edge-enhancing sharpening filter
static constexpr uint32_t kPsFilterBilinear    = (3U << kPsFilterShift);     // Bilinear filter

inline uint16_t nearestCoefForIndex(uint32_t idx) {
	return ((idx % kPsCoefNumTaps) == 3) ? kPsNearestCenterTap : kPsNearestSideTap;
}

inline const char *filterName(uint32_t psCtrlVal) {
	switch (psCtrlVal & kPsFilterMask) {
		case kPsFilterMedium:      return "medium-7x5";
		case kPsFilterProgrammed:  return "programmed-nn";
		case kPsFilterEdgeEnhance: return "edge-enhance";
		case kPsFilterBilinear:    return "bilinear";
		default:                   return "unknown";
	}
}

inline const char *scalerModeName(uint32_t psCtrlVal) {
	switch (psCtrlVal & kPsScalerModeMask) {
		case kPsScalerModeDyn: return "dynamic";
		case kPsScalerModeHq:  return "hq-7x5";
		default:               return "reserved";
	}
}

inline const char *legacyPfFilterName(uint32_t pfCtlVal) {
	switch ((pfCtlVal & kLegacyPfFilterMask) >> kLegacyPfFilterShift) {
		case 0:  return "programmed";
		case 1:  return "medium-3x3";
		case 2:  return "edge-enhance";
		case 3:  return "edge-soften";
		default: return "unknown";
	}
}

} // namespace IntelScaler

#endif /* intel_scaler_regs_hpp */
