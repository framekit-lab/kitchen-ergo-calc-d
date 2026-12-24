# kitchen-ergo-calc (D / DUB)

Zero-dependency D library for residential kitchen ergonomics and preliminary layout checks using **imperial units (`inches` and `feet`)**:

- **Work triangle evaluation** — checks each leg against `4–9 ft` and total perimeter against `12–26 ft`.
- **Island aisle clearance** — compares walkway width against `42 in` (single cook) and `48 in` (multiple cooks) guidelines.
- **Countertop overhang safety** — estimates maximum unsupported seating overhang by material and slab thickness, with bracket/corbel support guidance.
- **Backsplash tile & waste estimator** — computes net square footage from inches, applies waste factor, and rounds up to full tile boxes.
- **Base cabinet linear run check** — verifies wall length allocation across cabinets, appliances, and left/right end fillers.

## Usage

```d
import kitchen_ergo_calc;

// 1. Kitchen work triangle (feet)
auto tri = evaluateWorkTriangle(WorkTriangleInput(6.0, 7.0, 8.0));
assert(tri.valid);
assert(tri.totalFt == 21.0);

// 2. Island aisle clearance (inches)
auto aisle = evaluateIslandAisle(48.0, true);
assert(aisle.status == AisleStatus.comfortable);

// 3. Countertop overhang support check (inches)
auto overhang = evaluateCountertopOverhang(CountertopMaterial.quartz, 1.25, 10.0);
assert(overhang.safeWithoutSupport);

// 4. Backsplash tile box estimate (inches + sq ft per box)
auto tiles = estimateBacksplashTiles(TileEstimateInput(120.0, 18.0, 10.0, 10.0));
assert(tiles.valid);
assert(tiles.boxesNeeded == 2);

// 5. Base cabinet linear run check (inches)
auto run = checkBaseCabinetRun(BaseCabinetRunInput(
    144.0,
    [30.0, 36.0, 24.0, 21.0],
    1.5,
    1.5,
    1.5,
    [30.0]
));
assert(run.valid);
assert(run.remainingInches == 0.0);
```

## Notes & Scope

All calculations are preliminary planning aids in imperial units (`inches` / `feet`). Always verify real-world measurements, appliance clearances, lighting, and physical material samples with your fabricator or installer before ordering materials.

## Online References

- Whole-kitchen layout planning and scope comparison: [Kitchen Layout AI Kitchen Design](https://kitchenlayout.net/ai-kitchen-design)
- Preview countertop materials on your own kitchen photo: [Countertop Visualizer](https://kitchenlayout.net/tools/countertop-visualizer)
- Visual renovation preview tools for comparing patterns, proportions, and approximate colors: [Kitchen Layout](https://kitchenlayout.net/)

## License

MIT License — see [LICENSE](LICENSE).
