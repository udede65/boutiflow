import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// The app's screens use a light header even when the system is in dark mode.
const appStatusBarStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarBrightness: Brightness.light,
  statusBarIconBrightness: Brightness.dark,
);
