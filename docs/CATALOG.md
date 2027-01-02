# Catalog

389 pieces, all built in code when they are needed. Nothing is downloaded, the app comes without model files, and no piece uses somebody else's model, texture or picture, so there is no licence to follow.

| Group | Pieces |
|---|---|
| Seating | 35 |
| Tables | 26 |
| Beds | 15 |
| Storage | 51 |
| Lighting | 28 |
| Kitchen | 31 |
| Bathroom | 18 |
| Appliances | 41 |
| Electronics | 39 |
| Decor | 36 |
| Sport | 8 |
| Outdoor | 19 |
| Heating | 11 |
| Connections | 31 |

## How a piece is made

| Part | Where | What it says |
|---|---|---|
| `CatalogItem` | `SDCatalog/Catalog+*.swift` | Name, group, rooms, styles, search words, size, how far the size may change, where it goes, finishes |
| `Shape` | `SDCatalog/Shape.swift` | The kind of shape and its details, such as how many seats or drawers |
| `FurnitureMesher` | `SDParametric/Furniture/` | The triangles, for any size |
| `ItemSymbol` | `SDPlan2D` | The drawing on the plan |

Its picture in the catalog is drawn from the same shape.

## Your own models

**My Models** in the app takes USDZ, GLB, OBJ, STL and PLY files. `ModelFile` and `GLBReader` read them, `PreparedModel` cuts pictures into colors, joins corners and takes triangles away, and the result is an `OwnPiece`. The app keeps them in `Projects/pieces`, and every project has copies of those it uses. They never leave the phone unless you share a project or a backup. Mind the licence of a model before you share it.

## Add a piece

1. If a `Shape` fits, add a `CatalogItem` to the file of its group. Sizes are `cm(width, depth, height)`, the order shops use.
2. Otherwise add a case to `Shape`, a mesher and a plan symbol. The compiler names every place that needs one.
3. Front faces forward (+z), the middle of the base is the origin.
4. Run `swift test --package-path Packages/Core --filter "Catalog|Furniture|Shape"`. The tests check that ids and names are unique, that the shape fills its size to the millimetre, that it has no more than 15,000 triangles, and that every room type has something.

Ids are stored in projects. Never change or reuse one. A piece that should go moves to `unlisted`, so that old projects still open.

## Real products

They have the real name and the size the maker publishes, because people plan with them. The shape is ours and shows the kind of product, not its exact look. No logos and no models of makers, as their licences don't allow passing them on. Names belong to their owners. SpaceDraft has nothing to do with them.

Sizes were read on the makers' own pages on 2027-01-01, in millimetres, width x depth x height. Where a maker gives two depths, this is the one with the door or handle. Models and sizes change, so check before you buy.

To add one: take the size from the maker's own page, not from a shop, and give its address as the source. A test makes sure that every product is in this table.

| Product | Size | Source |
|---|---|---|
| Samsung QLED Q8F 43″, on the Wall | 966 x 26 x 559 | https://www.samsung.com/uk/tvs/qled-tv/q8f-43-inch-qled-4k-smart-tv-qe43q8faauxxu/ |
| Samsung QLED Q8F 43″, on a Stand | 966 x 198 x 615 | https://www.samsung.com/uk/tvs/qled-tv/q8f-43-inch-qled-4k-smart-tv-qe43q8faauxxu/ |
| Samsung QLED Q8F 50″, on the Wall | 1118 x 26 x 644 | https://www.samsung.com/uk/tvs/qled-tv/q8f-50-inch-qled-4k-smart-tv-qe50q8faauxxu/ |
| Samsung QLED Q8F 50″, on a Stand | 1118 x 239 x 702 | https://www.samsung.com/uk/tvs/qled-tv/q8f-50-inch-qled-4k-smart-tv-qe50q8faauxxu/ |
| Samsung The Frame 55″, on the Wall | 1238 x 25 x 709 | https://www.samsung.com/uk/lifestyle-tvs/the-frame/ls03ha-55-inch-the-frame-qled-4k-vision-ai-smart-tv-black-qe55ls03hauxxu/ |
| Samsung The Frame 55″, on a Stand | 1238 x 228 x 743 | https://www.samsung.com/uk/lifestyle-tvs/the-frame/ls03ha-55-inch-the-frame-qled-4k-vision-ai-smart-tv-black-qe55ls03hauxxu/ |
| Samsung OLED S83H 55″, on the Wall | 1226 x 34 x 706 | https://www.samsung.com/uk/tvs/oled-tv/s85h-55-inch-4k-smart-tv-qe55s83haexxu/ |
| Samsung OLED S83H 55″, on a Stand | 1226 x 235 x 764 | https://www.samsung.com/uk/tvs/oled-tv/s85h-55-inch-4k-smart-tv-qe55s83haexxu/ |
| Samsung Neo QLED QN80H 65″, on the Wall | 1443 x 52 x 831 | https://www.samsung.com/uk/tvs/qled-tv/qn80h-65-inch-neo-qled-4k-mini-led-smart-tv-qe65qn80hauxxu/ |
| Samsung Neo QLED QN80H 65″, on a Stand | 1443 x 257 x 867 | https://www.samsung.com/uk/tvs/qled-tv/qn80h-65-inch-neo-qled-4k-mini-led-smart-tv-qe65qn80hauxxu/ |
| Samsung QLED Q8F 75″, on the Wall | 1677 x 27 x 960 | https://www.samsung.com/uk/tvs/qled-tv/q8f-75-inch-qled-4k-smart-tv-qe75q8faauxxu/ |
| Samsung QLED Q8F 75″, on a Stand | 1677 x 328 x 1018 | https://www.samsung.com/uk/tvs/qled-tv/q8f-75-inch-qled-4k-smart-tv-qe75q8faauxxu/ |
| Samsung Neo QLED QN70H 85″, on the Wall | 1901 x 27 x 1086 | https://www.samsung.com/uk/tvs/qled-tv/qn70h-85-inch-neo-qled-4k-mini-led-smart-tv-qe85qn70hauxxu/ |
| Samsung Neo QLED QN70H 85″, on a Stand | 1901 x 366 x 1142 | https://www.samsung.com/uk/tvs/qled-tv/qn70h-85-inch-neo-qled-4k-mini-led-smart-tv-qe85qn70hauxxu/ |
| LG OLED C6 55″, on the Wall | 1222 x 45 x 703 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled55c66lb/ |
| LG OLED C6 55″, on a Stand | 1222 x 230 x 757 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled55c66lb/ |
| LG OLED C5 65″, on the Wall | 1441 x 45 x 826 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled65c55la/ |
| LG OLED C5 65″, on a Stand | 1441 x 230 x 880 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled65c55la/ |
| LG OLED C6 77″, on the Wall | 1711 x 47 x 982 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled77c65la/ |
| LG OLED C6 77″, on a Stand | 1711 x 267 x 1035 | https://www.lg.com/uk/tvs-soundbars/oled-evo/oled77c65la/ |
| Samsung Side-by-Side Fridge RS70F65 | 912 x 726 x 1784 | https://www.samsung.com/uk/refrigerators/side-by-side/refrigerator-sbs-rs70f-basic-bespoke-ai-series-6-side-by-side-fridge-freezer-with-spacemax-640l-silver-rs70f65keteu/ |
| Samsung Fridge Freezer RB38C602 | 595 x 658 x 2030 | https://www.samsung.com/uk/refrigerators/bottom-mount-freezer/rb7300t-390l-silver-rb38c602cs9-eu/ |
| Samsung French-Door Fridge RF65DG960 | 912 x 723 x 1830 | https://www.samsung.com/uk/refrigerators/multi-door/rf9000d-rf9000dc-t-style-french-door-beverage-center-645l-silver-rf65dg960esreu/ |
| Samsung Washing Machine WW90CGC04 | 600 x 635 x 850 | https://www.samsung.com/uk/washers-and-dryers/washing-machines/ww5000c-front-loading-eco-bubble-a-10percent-extra-energy-saving-smartthings-ai-energy-mode-9kg-black-ww90cgc04dabeu/ |
| Samsung Tumble Dryer DV90DG52 | 600 x 650 x 850 | https://www.samsung.com/uk/washers-and-dryers/dryers/dv5000d-dryer-space-max-hygiene-care-smartthings-ai-energy-mode-9kg-white-dv90dg52a0aeeu/ |
| Samsung Dishwasher DW90H79 | 598 x 600 x 845 | https://www.samsung.com/uk/dishwashers/freestanding/dw90h-24-dish-washer-energy-efficiency-ai-wash-3rd-rack-washing-system-14-place-settings-black-dw90h79laffu4/ |
| Samsung Oven NV7B5740 | 595 x 570 x 596 | https://www.samsung.com/uk/cooking-appliances/ovens/nv7000b-5series-dual-cook-flex-simple-steam-5series-dual-cook-flex-nv7b5740tas-u4/ |
| Samsung Induction Hob NZ64F3 | 590 x 520 x 57 | https://www.samsung.com/uk/cooking-appliances/hobs/burner-induction-hob-nz64f3nm1ab-ur/ |
| Samsung Built-In Microwave MG22M8274 | 595 x 320 x 380 | https://www.samsung.com/uk/microwave-ovens/grill/mq8000m-mg22m8274at-e3/ |
| Samsung Soundbar Q800H | 1111 x 120 x 60 | https://www.samsung.com/uk/audio-devices/soundbar/q800h-black-hw-q800h-xu/ |
| Samsung WindFree Air Conditioner AR70F12 | 820 x 215 x 299 | https://www.samsung.com/latin_en/air-conditioners/wall-mount/ai-fast-comfort-cooling-comfort-drying-for-coldfree-dehumidification-ar70f12d1bbnap/ |
| Samsung WindFree Avant Air Conditioner AR09 | 889 x 215 x 299 | https://images.samsung.com/is/content/samsung/assets/it/business/climate/downloadfile/Samsung-Climate-Solutions_SchedaTecnica_WindFree-Avant_2022.pdf |
| LG Washing Machine F4X7009 | 600 x 620 x 850 | https://www.lg.com/uk/laundry/washing-machines/f4x7009tsb/ |
| LG Fridge Freezer GBBS524 | 597 x 674 x 2030 | https://www.lg.com/uk/fridge-freezers/tall-fridge-freezers/gbbs524cev/ |
| Bosch Series 8 Oven HBG7741 | 594 x 548 x 595 | https://www.bosch-home.co.uk/en/product/HBG7741B1B |
| Bosch Series 4 Induction Hob PIE631 | 592 x 522 x 51 | https://www.bosch-home.co.uk/en/product/PIE631BB5E |
| Bosch Dishwasher SMS6ZCI10 | 600 x 600 x 845 | https://www.bosch-home.co.uk/en/product/SMS6ZCI10G |
| Bosch Washing Machine WGG254 | 598 x 632 x 845 | https://www.bosch-home.co.uk/en/product/WGG254F1GB |
| Bosch Series 4 Fridge Freezer KGN392 | 600 x 665 x 2030 | https://www.bosch-home.co.uk/en/product/KGN392WDFG |
| IKEA KALLAX Shelf, 2 by 2 | 765 x 390 x 765 | https://www.ikea.com/gb/en/p/kallax-shelving-unit-white-20275814/ |
| IKEA KALLAX Shelf, 2 by 4 | 765 x 390 x 1465 | https://www.ikea.com/gb/en/p/kallax-shelving-unit-white-80275887/ |
| IKEA KALLAX Shelf, 4 by 4 | 1470 x 390 x 1465 | https://www.ikea.com/gb/en/p/kallax-shelving-unit-high-gloss-white-20305745/ |
| IKEA BILLY Bookcase | 800 x 280 x 2020 | https://www.ikea.com/gb/en/p/billy-bookcase-white-00263850/ |
| IKEA MALM Bed 160 | 1760 x 2090 x 1000 | https://www.ikea.com/de/de/p/malm-bettgestell-hoch-weiss-leirsund-s59019842/ |
| IKEA MALM Bed 180 | 1960 x 2090 x 1000 | https://www.ikea.com/de/de/p/malm-bettgestell-hoch-weiss-leirsund-s19019844/ |
| IKEA MALM Chest of 6 Drawers | 1600 x 480 x 780 | https://www.ikea.com/au/en/p/malm-chest-of-6-drawers-white-40617312/ |
| IKEA HEMNES Chest of 8 Drawers | 1600 x 500 x 960 | https://www.ikea.com/de/de/p/hemnes-kommode-mit-8-schubladen-weiss-gebeizt-10239280/ |
| IKEA LACK Side Table | 550 x 550 x 450 | https://www.ikea.com/gb/en/p/lack-side-table-white-stained-oak-effect-70319028/ |
| IKEA POÄNG Armchair | 680 x 820 x 1000 | https://www.ikea.com/gb/en/p/poaeng-armchair-birch-veneer-gunnared-light-beige-s79642344/ |
| IKEA EKTORP Three-Seat Sofa | 2180 x 880 x 880 | https://www.ikea.com/gb/en/p/ektorp-3-seat-sofa-hakebo-dark-grey-s79509000/ |
| IKEA KIVIK Three-Seat Sofa | 2270 x 950 x 830 | https://www.ikea.com/gb/en/p/kivik-3-seat-sofa-grann-bomstad-black-00519530/ |
| IKEA LISABO Dining Table | 1400 x 780 x 740 | https://www.ikea.com/gb/en/p/lisabo-table-ash-veneer-70294339/ |
| IKEA MICKE Desk | 1050 x 500 x 750 | https://www.ikea.com/gb/en/p/micke-desk-white-80213074/ |
| IKEA BESTÅ TV Bench | 1800 x 420 x 380 | https://www.ikea.com/gb/en/p/besta-tv-bench-with-doors-white-hanviken-white-s69330687/ |
| IKEA PAX Wardrobe Frame | 998 x 580 x 2364 | https://www.ikea.com/gb/en/p/pax-wardrobe-frame-white-80458207/ |
| IKEA MARKUS Office Chair | 620 x 600 x 1290 | https://www.ikea.com/gb/en/p/markus-office-chair-vissle-light-grey-50521861/ |
| Roca Ona Wall-Hung Toilet | 360 x 530 x 290 | https://www.export.roca.com/products/wall-hung-roca-rimless-wc-346687..0 |
| Roca Meridian Washbasin | 600 x 460 x 150 | https://www.export.roca.com/products/wall-hung-fineceramic-basin-327742..0 |
| Roca The Gap Bathtub | 1700 x 700 x 540 | https://www.uk.roca.com/products/rectangular-acrylic-bath-024717..0 |
