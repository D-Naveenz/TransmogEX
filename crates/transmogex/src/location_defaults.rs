//! Stock fixture positions and default anchor transforms.
use super::{Anchor, IDENTITY, Location, facing};

pub(super) fn fixtures() -> Vec<Location> {
    let mut fixtures = vec![
        Location::new(
            "TXEX",
            "H10",
            "Wardrobe",
            1,
            [-1386.3042, 1267.1194, 123.1476],
            IDENTITY,
            "",
        ),
        Location::new(
            "TXEX",
            "Northside",
            "Wardrobe",
            1,
            [-1502.7657, 2231.4819, 22.4775],
            [0.0, 0.0, 0.300706, 0.953717],
            "",
        ),
        Location::new(
            "TXEX",
            "Japantown",
            "Wardrobe",
            1,
            [-787.8031, 987.3224, 29.2268],
            [0.0, 0.0, -0.997194, 0.074857],
            "",
        ),
        Location::new(
            "TXEX",
            "Glen",
            "Wardrobe",
            1,
            [-1522.0165, -972.4020, 91.1912],
            [0.0, 0.0, 1.0, 0.0],
            "",
        ),
        Location::new(
            "TXEX",
            "CorpoPlaza",
            "Wardrobe",
            1,
            [-1619.3364, 357.4474, 50.0528],
            [0.0, 0.0, 1.0, 0.0],
            "",
        ),
        Location::new(
            "TXEX",
            "H10",
            "Shower",
            2,
            [-1383.1106, 1278.0741, 123.1386],
            facing(84.9329),
            "#mq000_shower",
        ),
        Location::new(
            "TXEX",
            "H10",
            "StoryShower",
            2,
            [-1383.28, 1278.58, 123.18],
            IDENTITY,
            "",
        ),
        Location::new(
            "TXEX",
            "Northside",
            "Shower",
            2,
            [-1508.6138, 2227.1814, 22.2737],
            facing(30.32418),
            "#dlc6_apart_wat_nid_shower",
        ),
        Location::new(
            "TXEX",
            "Glen",
            "Shower",
            2,
            [-1529.0867, -969.4290, 91.2159],
            facing(-2.688),
            "#dlc6_apart_hey_gle_shower",
        ),
        Location::new(
            "TXEX",
            "Japantown",
            "Shower",
            2,
            [-778.5853, 972.7643, 29.0843],
            [0.0, 0.0, -0.758055, -0.652191],
            "#dlc6_apart_wbr_jpn_shower",
        ),
        Location::new(
            "TXEX",
            "CorpoPlaza",
            "Shower",
            2,
            [-1623.9797, 352.9671, 51.3442],
            [0.0, 0.0, 0.701374, -0.712794],
            "#dlc6_apart_cct_dtn_dvc_shower",
        ),
        Location::new(
            "TXEX",
            "H10",
            "Toilet",
            3,
            [-1378.9633, 1277.7616, 123.1249],
            [0.0, 0.0, -0.675590, -0.737278],
            "",
        ),
        Location::new(
            "TXEX",
            "Northside",
            "Toilet",
            3,
            [-1506.8584, 2224.8855, 22.2000],
            [0.0, 0.0, -0.300706, -0.953717],
            "",
        ),
        Location::new(
            "TXEX",
            "Japantown",
            "Toilet",
            3,
            [-781.6398, 970.2739, 28.1689],
            [0.0, 0.0, -0.074858, -0.997194],
            "",
        ),
        Location::new(
            "TXEX",
            "Glen",
            "Toilet",
            3,
            [-1528.5735, -974.6248, 91.1500],
            [0.0, 0.0, 0.0, -1.0],
            "",
        ),
        Location::new(
            "TXEX",
            "CorpoPlaza",
            "Toilet",
            3,
            [-1619.1460, 351.9691, 49.2103],
            [0.0, 0.0, 0.0, 1.0],
            "",
        ),
        Location::new(
            "TXEX",
            "H10",
            "TowelRack",
            4,
            [-1380.7721, 1275.6711, 124.3206],
            [0.0, 0.0, 0.675590, 0.737278],
            "",
        ),
        Location::new(
            "TXEX",
            "Northside",
            "TowelRack",
            4,
            [-1508.1652, 2225.1353, 23.4444],
            [0.0, 0.0, -0.461750, 0.887010],
            "",
        ),
        Location::new(
            "TXEX",
            "Japantown",
            "TowelRack",
            4,
            [-780.5494, 973.0651, 29.7295],
            [0.0, 0.0, -0.997194, 0.074857],
            "",
        ),
        Location::new(
            "TXEX",
            "Glen",
            "TowelRack",
            4,
            [-1527.8914, -971.0381, 92.5320],
            facing(90.0),
            "",
        ),
        Location::new(
            "TXEX",
            "CorpoPlaza",
            "TowelRack",
            4,
            [-1620.0029, 352.1024, 50.9169],
            IDENTITY,
            "",
        ),
    ];
    for fixture in &mut fixtures {
        fixture.prompt = Anchor {
            source: 1,
            position: fixture.position,
            orientation: fixture.orientation,
        };
        fixture.animation = fixture.prompt;
        if fixture.kind == 2 {
            // The authored world anchor is at floor height. Several streamed
            // shower entities use a nozzle or mesh origin well above V's feet.
            fixture.animation.source = 2;
        }
        if fixture.kind == 4 {
            let position = match fixture.group.as_str() {
                "H10" => [-1381.50, 1275.73, 124.05],
                "Northside" => [-1508.02, 2225.39, 23.35],
                "Japantown" => [-780.49, 973.28, 29.55],
                "Glen" => [-1528.09, -971.08, 92.28],
                "CorpoPlaza" => [-1620.21, 352.16, 50.65],
                _ => unreachable!("built-in towel rack group"),
            };
            fixture.prompt = Anchor {
                source: 2,
                position,
                orientation: fixture.orientation,
            };
            fixture.animation.source = 2;
        }
        if fixture.kind == 3 {
            let [_, _, z, w] = fixture.orientation;
            let [x, y, height] = fixture.position;
            fixture.prompt = Anchor {
                source: 2,
                position: [
                    x - 0.55 * (2. * z * w),
                    y + 0.55 * (1. - 2. * z * z),
                    height + 0.75,
                ],
                orientation: fixture.orientation,
            };
            fixture.animation = Anchor {
                source: 2,
                position: fixture.position,
                orientation: [0., 0., w, -z],
            };
            match fixture.group.as_str() {
                "H10" => {
                    fixture.prompt.position = [-1380.42, 1277.81, 123.87];
                    fixture.animation.position = [-1379.708984, 1277.796997, 123.171997];
                    fixture.animation.orientation = facing(86.943001);
                }
                "Glen" => {
                    fixture.animation.position = [-1528.545044, -974.101013, 91.176270];
                    fixture.animation.orientation = facing(2.193000);
                }
                _ => {}
            }
        }
    }
    fixtures
}
