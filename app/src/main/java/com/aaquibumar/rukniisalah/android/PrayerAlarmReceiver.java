package com.aaquibumar.rukniisalah.android;
import android.content.*;
public final class PrayerAlarmReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context,Intent intent){if(ReminderScheduler.ALARM.equals(intent.getAction()))ReminderScheduler.fire(context,intent.getLongExtra("when",0));}
}
