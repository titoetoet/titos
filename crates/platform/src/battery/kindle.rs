// Kindle battery (Titos). Paths from KOReader's Kindle Oasis 3 and PaperWhite 6 entries:
// the Oasis 3 has a MAX77796 PMIC, the Paperwhite 12 a ROHM BD71827.

use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use anyhow::{Error, Context, format_err};
use super::{Battery, Status};

// (capacity, charging status), the first whose files exist.
const PATHS: [(&str, &str); 2] = [
    ("/sys/class/power_supply/max77796-battery/capacity", "/sys/class/power_supply/max77796-charger/status"),
    ("/sys/class/power_supply/bd71827_bat/capacity", "/sys/class/power_supply/bd71827_bat/status"),
];

pub struct KindleBattery {
    capacity: File,
    status: File,
}

impl KindleBattery {
    pub fn new() -> Result<KindleBattery, Error> {
        let (capacity_path, status_path) = PATHS.iter().copied()
                                               .find(|(c, _)| std::path::Path::new(c).exists())
                                               .unwrap_or(PATHS[0]);
        let capacity = File::open(capacity_path)
                            .with_context(|| format!("can't open {}", capacity_path))?;
        let status = File::open(status_path)
                          .with_context(|| format!("can't open {}", status_path))?;
        Ok(KindleBattery { capacity, status })
    }
}

fn read_value(file: &mut File) -> Result<String, Error> {
    let mut buf = String::new();
    file.seek(SeekFrom::Start(0))?;
    file.read_to_string(&mut buf)?;
    Ok(buf.trim_end().to_string())
}

impl Battery for KindleBattery {
    fn capacity(&mut self) -> Result<Vec<f32>, Error> {
        let value = read_value(&mut self.capacity)?;
        // The fuel gauge reports more than 100 (e.g. 111) when full and still charging.
        // Something else than a number: unknown, not empty (Titos turns the Kindle off below a few %).
        let level = value.parse::<f32>().map_err(|_| format_err!("unexpected battery capacity: {:?}", value))?;
        Ok(vec![level.clamp(0.0, 100.0)])
    }

    fn status(&mut self) -> Result<Vec<Status>, Error> {
        let status = match read_value(&mut self.status)?.as_str() {
            "Discharging" => Status::Discharging,
            "Charging" => Status::Charging,
            "Not charging" | "Full" => Status::Charged,
            _ => Status::Unknown,
        };
        Ok(vec![status])
    }
}
