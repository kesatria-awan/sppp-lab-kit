<?php
// SPPP training lab app settings (Lab 1B reads these; Lab 1C fault C breaks DATA_FILE).
// The app has no database: it reads its orders from a data file in the app folder.
define('APP_NAME', 'Cargo Orders');
define('DATA_FILE', __DIR__ . '/data/orders.csv');
define('LOW_DISK_GB', 2);   // show a warning when the app's drive has less free space than this
