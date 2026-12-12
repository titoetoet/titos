// Kindle battery (Titos). Paths from KOReader's Kindle Oasis 3 entry.

use std::fs::File;
use std::io::{Read, Seek, SeekFrom};
use anyhow::{Error, Context};
use super::{Battery, Status};

const BATTERY_CAPACITY: &str = "/sys/class/power_supply/max77796-battery/capacity";
const CHARGER_STATUS: &str = "/sys/class/power_supply/max77796-charger/status";

pub struct KindleBattery {
    capacity: File,
    status: File,
}

impl KindleBattery {
    pub fn new() -> Result<KindleBattery, Error> {
        let capacity = File::open(BATTERY_CAPACITY)
                            .with_context(|| format!("can't open {}", BATTERY_CAPACITY))?;
        let status = File::open(CHARGER_STATUS)
                          .with_context(|| format!("can't open {}", CHARGER_STATUS))?;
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
        Ok(vec![value.parse::<f32>().unwrap_or(0.0).clamp(0.0, 100.0)])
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
