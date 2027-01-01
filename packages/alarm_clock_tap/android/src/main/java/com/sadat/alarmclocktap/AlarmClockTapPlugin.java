package com.sadat.alarmclocktap;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public class AlarmClockTapPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
  private static final String RECEIVER =
      "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver";

  private Context context;
  private MethodChannel channel;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    context = binding.getApplicationContext();
    channel = new MethodChannel(binding.getBinaryMessenger(), "jamaat_time/alarm_clock_tap");
    channel.setMethodCallHandler(this);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    channel.setMethodCallHandler(null);
  }

  @Override
  public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
    if (!call.method.equals("openAppOnTap")) {
      result.notImplemented();
      return;
    }
    Number id = call.argument("id");
    Number at = call.argument("at");
    if (id == null || at == null) {
      result.error("bad_args", "id and at are required", null);
      return;
    }
    try {
      result.success(openAppOnTap(id.intValue(), at.longValue()));
    } catch (RuntimeException e) {
      result.error("set_failed", e.toString(), null);
    }
  }

  private boolean openAppOnTap(int id, long at) {
    // Must match the plugin's own PendingIntent (component, request code and
    // flags). NO_CREATE returns that one with its notification payload intact,
    // so setting it again replaces the alarm instead of adding a second one.
    Intent target = new Intent().setComponent(new ComponentName(context, RECEIVER));
    PendingIntent operation =
        PendingIntent.getBroadcast(
            context, id, target, PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
    Intent launch = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
    AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
    if (operation == null || launch == null || alarms == null) return false;

    PendingIntent openApp =
        PendingIntent.getActivity(
            context, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    alarms.setAlarmClock(new AlarmManager.AlarmClockInfo(at, openApp), operation);
    return true;
  }
}
