/// Zero-dependency residential kitchen ergonomics and layout planning library for D.
/// All measurements use imperial units (inches and feet).
///
/// Online reference: https://kitchenlayout.net/ai-kitchen-design
module kitchen_ergo_calc;

import std.format : format;
import std.math : ceil, isFinite;

/// Work triangle lower and upper bounds in feet.
enum double MIN_TRIANGLE_LEG_FT = 4.0;
enum double MAX_TRIANGLE_LEG_FT = 9.0;
enum double MIN_TRIANGLE_TOTAL_FT = 12.0;
enum double MAX_TRIANGLE_TOTAL_FT = 26.0;

/// Minimum recommended walkway aisle clearances in inches.
enum double MIN_PASSAGE_AISLE_IN = 36.0;
enum double SINGLE_COOK_AISLE_IN = 42.0;
enum double MULTI_COOK_AISLE_IN = 48.0;

/// Default recommended end filler width in inches for wall clearance.
enum double DEFAULT_MIN_FILLER_IN = 1.5;

/// Default backsplash tile waste allowance percentage.
enum double DEFAULT_TILE_WASTE_PERCENT = 10.0;

// ---------------------------------------------------------------------------
// 1. Kitchen Work Triangle (feet)
// ---------------------------------------------------------------------------

/// Leg lengths of a kitchen work triangle in feet.
struct WorkTriangleInput
{
    double sinkToStoveFt;
    double stoveToFridgeFt;
    double fridgeToSinkFt;
}

/// Evaluation result for a kitchen work triangle.
struct WorkTriangleReport
{
    bool valid;
    double totalFt;
    string[] errors;
    string[] warnings;
}

/// Evaluates whether the work triangle legs stay within 4-9 ft each
/// and the combined perimeter stays within 12-26 ft.
WorkTriangleReport evaluateWorkTriangle(WorkTriangleInput input) @safe
{
    string[] errors;
    string[] warnings;

    const double[3] legs = [input.sinkToStoveFt, input.stoveToFridgeFt, input.fridgeToSinkFt];
    const string[3] labels = ["sink-to-stove", "stove-to-fridge", "fridge-to-sink"];

    double total = 0.0;
    foreach (i, leg; legs)
    {
        if (!isFinite(leg) || leg <= 0.0)
        {
            errors ~= format!"Invalid %s leg length (%g ft); expected a positive finite number"(
                labels[i], leg);
            continue;
        }
        total += leg;
        if (leg < MIN_TRIANGLE_LEG_FT)
        {
            warnings ~= format!"%s leg (%g ft) is shorter than the recommended %g ft minimum"(
                labels[i], leg, MIN_TRIANGLE_LEG_FT);
        }
        else if (leg > MAX_TRIANGLE_LEG_FT)
        {
            warnings ~= format!"%s leg (%g ft) exceeds the recommended %g ft maximum"(
                labels[i], leg, MAX_TRIANGLE_LEG_FT);
        }
    }

    if (errors.length == 0)
    {
        if (total < MIN_TRIANGLE_TOTAL_FT)
        {
            warnings ~= format!"Total work triangle (%g ft) is under the recommended %g ft minimum"(
                total, MIN_TRIANGLE_TOTAL_FT);
        }
        else if (total > MAX_TRIANGLE_TOTAL_FT)
        {
            warnings ~= format!"Total work triangle (%g ft) exceeds the recommended %g ft maximum"(
                total, MAX_TRIANGLE_TOTAL_FT);
        }
    }

    const bool ok = errors.length == 0 && warnings.length == 0;
    return WorkTriangleReport(ok, total, errors, warnings);
}

// ---------------------------------------------------------------------------
// 2. Island Aisle Clearance (inches)
// ---------------------------------------------------------------------------

/// Clearance classification for a kitchen island work aisle.
enum AisleStatus
{
    invalid,
    tooNarrow,
    singleCookOnly,
    comfortable,
}

/// Evaluation report for island aisle width in inches.
struct AisleAssessment
{
    bool valid;
    AisleStatus status;
    double widthInches;
    double recommendedMinInches;
    double shortfallInches;
    string message;
}

/// Evaluates walkway aisle width (inches) between a kitchen island and
/// opposing cabinets or appliances.
/// Single-cook minimum: 42 in; multi-cook minimum: 48 in.
AisleAssessment evaluateIslandAisle(double widthInches, bool multipleCooks = false) @safe
{
    const double target = multipleCooks ? MULTI_COOK_AISLE_IN : SINGLE_COOK_AISLE_IN;

    if (!isFinite(widthInches) || widthInches <= 0.0)
    {
        return AisleAssessment(
            false,
            AisleStatus.invalid,
            widthInches,
            target,
            target,
            "Aisle width must be a positive finite measurement in inches."
        );
    }

    const double shortfall = widthInches < target ? target - widthInches : 0.0;

    if (widthInches < MIN_PASSAGE_AISLE_IN)
    {
        return AisleAssessment(
            false,
            AisleStatus.tooNarrow,
            widthInches,
            target,
            shortfall,
            format!"%g in aisle is too narrow; even a basic walkway needs at least %g in."(
                widthInches, MIN_PASSAGE_AISLE_IN)
        );
    }

    if (widthInches < SINGLE_COOK_AISLE_IN)
    {
        return AisleAssessment(
            false,
            AisleStatus.tooNarrow,
            widthInches,
            target,
            shortfall,
            format!"%g in aisle is below the %g in single-cook guideline (short by %g in)."(
                widthInches, SINGLE_COOK_AISLE_IN, shortfall)
        );
    }

    if (widthInches < MULTI_COOK_AISLE_IN)
    {
        if (multipleCooks)
        {
            return AisleAssessment(
                false,
                AisleStatus.singleCookOnly,
                widthInches,
                target,
                shortfall,
                format!"%g in aisle works for one cook, but multi-cook kitchens should target %g in (short by %g in)."(
                    widthInches, MULTI_COOK_AISLE_IN, shortfall)
            );
        }
        return AisleAssessment(
            true,
            AisleStatus.singleCookOnly,
            widthInches,
            target,
            0.0,
            format!"%g in aisle meets the %g in single-cook guideline."(
                widthInches, SINGLE_COOK_AISLE_IN)
        );
    }

    return AisleAssessment(
        true,
        AisleStatus.comfortable,
        widthInches,
        target,
        0.0,
        format!"%g in aisle meets the %g in multi-cook guideline."(
            widthInches, MULTI_COOK_AISLE_IN)
    );
}

// ---------------------------------------------------------------------------
// 3. Countertop Overhang Safety Check (inches)
// ---------------------------------------------------------------------------

/// Common residential countertop materials.
enum CountertopMaterial
{
    laminate,
    butcherBlock,
    solidSurface,
    granite,
    quartz,
    marble,
}

/// Overhang safety check result in inches.
struct OverhangCheck
{
    bool valid;
    bool safeWithoutSupport;
    double maxUnsupportedInches;
    double overhangInches;
    string supportRecommendation;
    string[] warnings;
}

/// Returns the conservative unsupported overhang limit in inches for a given
/// countertop material and nominal slab thickness in inches.
double maxUnsupportedOverhangInches(CountertopMaterial material, double thicknessInches) pure nothrow @safe @nogc
{
    if (!isFinite(thicknessInches) || thicknessInches <= 0.0)
        return 0.0;

    final switch (material)
    {
    case CountertopMaterial.laminate:
        return thicknessInches >= 1.5 ? 6.0 : 4.0;
    case CountertopMaterial.butcherBlock:
        return thicknessInches >= 1.5 ? 12.0 : 8.0;
    case CountertopMaterial.solidSurface:
        return thicknessInches >= 1.0 ? 8.0 : 6.0;
    case CountertopMaterial.granite:
        return thicknessInches >= 1.25 ? 10.0 : 6.0;
    case CountertopMaterial.quartz:
        return thicknessInches >= 1.25 ? 12.0 : 8.0;
    case CountertopMaterial.marble:
        return thicknessInches >= 1.25 ? 8.0 : 5.0;
    }
}

/// Checks whether a countertop seating overhang (inches) is safe without
/// supplemental support hardware.
OverhangCheck evaluateCountertopOverhang(
    CountertopMaterial material,
    double thicknessInches,
    double overhangInches
) @safe
{
    string[] warnings;

    if (!isFinite(thicknessInches) || thicknessInches <= 0.0)
    {
        return OverhangCheck(
            false,
            false,
            0.0,
            overhangInches,
            "Provide a positive slab thickness in inches.",
            ["Invalid slab thickness."]
        );
    }

    if (!isFinite(overhangInches) || overhangInches < 0.0)
    {
        return OverhangCheck(
            false,
            false,
            0.0,
            overhangInches,
            "Provide a non-negative overhang depth in inches.",
            ["Invalid overhang depth."]
        );
    }

    const double maxUnsupported = maxUnsupportedOverhangInches(material, thicknessInches);
    const bool safe = overhangInches <= maxUnsupported;

    string rec;
    if (safe)
    {
        rec = "No supplemental bracket required under conservative guidelines; confirm with your fabricator.";
    }
    else if (overhangInches <= maxUnsupported + 4.0)
    {
        rec = "Add concealed steel flat-bar brackets or heavy-duty L-brackets spaced every 16-24 inches.";
        warnings ~= format!"Overhang (%g in) exceeds conservative unsupported limit (%g in)."(
            overhangInches, maxUnsupported);
    }
    else if (overhangInches <= 18.0)
    {
        rec = "Install structural corbels, welded steel frames, or half-wall knee supports anchored into framing.";
        warnings ~= format!"Deep overhang (%g in) requires structural support well beyond %g in."(
            overhangInches, maxUnsupported);
    }
    else
    {
        rec = "Add full legs, cabinetry panels, or post supports; overhangs over 18 in should not rely on cantilevers alone.";
        warnings ~= format!"Overhang (%g in) exceeds typical cantilevered seating depths."(
            overhangInches);
    }

    return OverhangCheck(true, safe, maxUnsupported, overhangInches, rec, warnings);
}

// ---------------------------------------------------------------------------
// 4. Backsplash Tile Box & Waste Estimator (inches -> sq ft)
// ---------------------------------------------------------------------------

/// Input parameters for backsplash tile quantity estimation.
struct TileEstimateInput
{
    double lengthInches;
    double heightInches;
    double coverageSqFtPerBox;
    double wastePercent = DEFAULT_TILE_WASTE_PERCENT;
    double openingAreaSqFt = 0.0;
}

/// Output summary of estimated backsplash tile square footage and boxes.
struct TileEstimateReport
{
    bool valid;
    double grossSqFt;
    double netSqFt;
    double wasteSqFt;
    double totalSqFtWithWaste;
    size_t boxesNeeded;
    string[] errors;
    string[] warnings;
}

/// Estimates backsplash tile boxes needed from run dimensions in inches,
/// deducting window or panel openings (sq ft) and adding a waste percentage.
TileEstimateReport estimateBacksplashTiles(TileEstimateInput input) @safe
{
    string[] errors;
    string[] warnings;

    if (!isFinite(input.lengthInches) || input.lengthInches <= 0.0)
        errors ~= "Backsplash length must be a positive finite measurement in inches.";
    if (!isFinite(input.heightInches) || input.heightInches <= 0.0)
        errors ~= "Backsplash height must be a positive finite measurement in inches.";
    if (!isFinite(input.coverageSqFtPerBox) || input.coverageSqFtPerBox <= 0.0)
        errors ~= "Box coverage must be a positive finite value in square feet.";
    if (!isFinite(input.wastePercent) || input.wastePercent < 0.0 || input.wastePercent > 50.0)
        errors ~= "Waste percentage must be between 0% and 50%.";
    if (!isFinite(input.openingAreaSqFt) || input.openingAreaSqFt < 0.0)
        errors ~= "Opening deduction area must be zero or positive (sq ft).";

    if (errors.length > 0)
        return TileEstimateReport(false, 0.0, 0.0, 0.0, 0.0, 0, errors, warnings);

    const double grossSqFt = (input.lengthInches * input.heightInches) / 144.0;
    if (input.openingAreaSqFt > grossSqFt)
    {
        errors ~= format!"Opening deduction (%g sq ft) exceeds gross backsplash area (%g sq ft)."(
            input.openingAreaSqFt, grossSqFt);
        return TileEstimateReport(false, grossSqFt, 0.0, 0.0, 0.0, 0, errors, warnings);
    }

    const double netSqFt = grossSqFt - input.openingAreaSqFt;
    const double wasteSqFt = netSqFt * (input.wastePercent / 100.0);
    const double totalSqFt = netSqFt + wasteSqFt;
    const size_t boxes = totalSqFt <= 0.0 ? 0 : cast(size_t) ceil(totalSqFt / input.coverageSqFtPerBox);

    if (input.wastePercent < 10.0)
    {
        warnings ~= "Waste factor below 10% may leave too few extra tiles for cuts and future repairs.";
    }
    else if (input.wastePercent >= 15.0)
    {
        warnings ~= "High waste factor selected (15%+); typical for herringbone or diagonal layouts.";
    }

    return TileEstimateReport(true, grossSqFt, netSqFt, wasteSqFt, totalSqFt, boxes, errors, warnings);
}

// ---------------------------------------------------------------------------
// 5. Base Cabinet Linear Run Clearance Check (inches)
// ---------------------------------------------------------------------------

/// Input for validating a single straight wall run of base cabinets and appliances.
struct BaseCabinetRunInput
{
    double wallLengthInches;
    const(double)[] cabinetWidthsInches;
    double leftEndFillerInches = DEFAULT_MIN_FILLER_IN;
    double rightEndFillerInches = DEFAULT_MIN_FILLER_IN;
    double minFillerInches = DEFAULT_MIN_FILLER_IN;
    const(double)[] applianceWidthsInches = null;
}

/// Summary of wall length utilization along a base cabinet run.
struct BaseCabinetRunReport
{
    bool valid;
    double wallLengthInches;
    double usedInches;
    double remainingInches;
    string[] errors;
    string[] warnings;
}

/// Checks whether base cabinets, appliances, and left/right end fillers fit
/// cleanly within a straight wall run measured in inches.
BaseCabinetRunReport checkBaseCabinetRun(BaseCabinetRunInput input) @safe
{
    string[] errors;
    string[] warnings;

    if (!isFinite(input.wallLengthInches) || input.wallLengthInches <= 0.0)
        errors ~= "Wall length must be a positive finite measurement in inches.";
    if (!isFinite(input.leftEndFillerInches) || input.leftEndFillerInches < 0.0)
        errors ~= "Left end filler must be zero or positive (inches).";
    if (!isFinite(input.rightEndFillerInches) || input.rightEndFillerInches < 0.0)
        errors ~= "Right end filler must be zero or positive (inches).";
    if (!isFinite(input.minFillerInches) || input.minFillerInches < 0.0)
        errors ~= "Minimum filler threshold must be zero or positive (inches).";

    double used = 0.0;
    if (isFinite(input.leftEndFillerInches) && input.leftEndFillerInches >= 0.0)
        used += input.leftEndFillerInches;
    if (isFinite(input.rightEndFillerInches) && input.rightEndFillerInches >= 0.0)
        used += input.rightEndFillerInches;

    foreach (i, w; input.cabinetWidthsInches)
    {
        if (!isFinite(w) || w <= 0.0)
            errors ~= format!"Cabinet #%d has invalid width (%g in)."(i, w);
        else
            used += w;
    }

    foreach (i, w; input.applianceWidthsInches)
    {
        if (!isFinite(w) || w <= 0.0)
            errors ~= format!"Appliance #%d has invalid width (%g in)."(i, w);
        else
            used += w;
    }

    if (input.cabinetWidthsInches.length == 0 && input.applianceWidthsInches.length == 0)
        warnings ~= "No cabinets or appliances specified in this run.";

    const double remaining = isFinite(input.wallLengthInches)
        ? input.wallLengthInches - used
        : 0.0;

    if (errors.length == 0)
    {
        if (remaining < -1e-6)
        {
            errors ~= format!"Cabinet run overflows wall by %g in (used %g in of %g in)."(
                -remaining, used, input.wallLengthInches);
        }
        else if (remaining > 1e-6)
        {
            warnings ~= format!"%g in remains unallocated along the %g in wall run."(
                remaining, input.wallLengthInches);
        }

        if (input.leftEndFillerInches < input.minFillerInches)
        {
            warnings ~= format!"Left end filler (%g in) is narrower than %g in; drawers or hardware may rub."(
                input.leftEndFillerInches, input.minFillerInches);
        }
        if (input.rightEndFillerInches < input.minFillerInches)
        {
            warnings ~= format!"Right end filler (%g in) is narrower than %g in; drawers or hardware may rub."(
                input.rightEndFillerInches, input.minFillerInches);
        }
    }

    return BaseCabinetRunReport(errors.length == 0, input.wallLengthInches, used, remaining, errors, warnings);
}

// ---------------------------------------------------------------------------
// Unit tests
// ---------------------------------------------------------------------------

private bool nearEq(double a, double b, double eps = 1e-6) pure nothrow @safe @nogc
{
    const double d = a - b;
    return d >= -eps && d <= eps;
}

unittest
{
    // 1. Work triangle checks
    const triOk = evaluateWorkTriangle(WorkTriangleInput(6.0, 7.0, 8.0));
    assert(triOk.valid);
    assert(nearEq(triOk.totalFt, 21.0));
    assert(triOk.errors.length == 0);
    assert(triOk.warnings.length == 0);

    const triShort = evaluateWorkTriangle(WorkTriangleInput(3.0, 4.0, 4.5));
    assert(!triShort.valid);
    assert(triShort.warnings.length >= 2); // short leg + short total

    const triBad = evaluateWorkTriangle(WorkTriangleInput(-1.0, 5.0, 6.0));
    assert(!triBad.valid);
    assert(triBad.errors.length == 1);

    // 2. Island aisle clearance checks
    const aislePinch = evaluateIslandAisle(32.0, false);
    assert(!aislePinch.valid);
    assert(aislePinch.status == AisleStatus.tooNarrow);

    const aisleSingleOk = evaluateIslandAisle(42.0, false);
    assert(aisleSingleOk.valid);
    assert(aisleSingleOk.status == AisleStatus.singleCookOnly);
    assert(nearEq(aisleSingleOk.shortfallInches, 0.0));

    const aisleMultiShort = evaluateIslandAisle(42.0, true);
    assert(!aisleMultiShort.valid);
    assert(aisleMultiShort.status == AisleStatus.singleCookOnly);
    assert(nearEq(aisleMultiShort.shortfallInches, 6.0));

    const aisleMultiOk = evaluateIslandAisle(48.0, true);
    assert(aisleMultiOk.valid);
    assert(aisleMultiOk.status == AisleStatus.comfortable);

    // 3. Countertop overhang checks
    const quartzOk = evaluateCountertopOverhang(CountertopMaterial.quartz, 1.25, 10.0);
    assert(quartzOk.valid);
    assert(quartzOk.safeWithoutSupport);
    assert(nearEq(quartzOk.maxUnsupportedInches, 12.0));

    const graniteWarn = evaluateCountertopOverhang(CountertopMaterial.granite, 1.25, 14.0);
    assert(graniteWarn.valid);
    assert(!graniteWarn.safeWithoutSupport);
    assert(graniteWarn.warnings.length == 1);

    const badThickness = evaluateCountertopOverhang(CountertopMaterial.marble, 0.0, 8.0);
    assert(!badThickness.valid);

    // 4. Backsplash tile box estimator
    // 120 in x 18 in = 2160 sq in = 15 sq ft; +10% waste = 16.5 sq ft -> 2 boxes of 10 sq ft
    const tiles = estimateBacksplashTiles(TileEstimateInput(120.0, 18.0, 10.0, 10.0, 0.0));
    assert(tiles.valid);
    assert(nearEq(tiles.grossSqFt, 15.0));
    assert(nearEq(tiles.netSqFt, 15.0));
    assert(nearEq(tiles.wasteSqFt, 1.5));
    assert(nearEq(tiles.totalSqFtWithWaste, 16.5));
    assert(tiles.boxesNeeded == 2);

    const tilesBad = estimateBacksplashTiles(TileEstimateInput(60.0, 18.0, 10.0, 10.0, 20.0));
    assert(!tilesBad.valid);
    assert(tilesBad.errors.length == 1);

    // 5. Base cabinet linear run check
    // 30 + 36 + 24 + 21 = 111; + 30 appliance = 141; + 1.5 + 1.5 fillers = 144 in exact fit
    const runExact = checkBaseCabinetRun(BaseCabinetRunInput(
        144.0,
        [30.0, 36.0, 24.0, 21.0],
        1.5,
        1.5,
        1.5,
        [30.0]
    ));
    assert(runExact.valid);
    assert(nearEq(runExact.usedInches, 144.0));
    assert(nearEq(runExact.remainingInches, 0.0));
    assert(runExact.warnings.length == 0);

    const runOverflow = checkBaseCabinetRun(BaseCabinetRunInput(
        120.0,
        [36.0, 36.0, 36.0, 24.0],
        1.5,
        1.5
    ));
    assert(!runOverflow.valid);
    assert(runOverflow.errors.length == 1);

    const runTightFiller = checkBaseCabinetRun(BaseCabinetRunInput(
        100.0,
        [36.0, 36.0, 27.0],
        0.5,
        0.5,
        1.5
    ));
    assert(runTightFiller.valid);
    assert(runTightFiller.warnings.length == 2);
}
