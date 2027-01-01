package com.aaquibumar.rukniisalah.android;
import android.content.*;
public final class RescheduleReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context,Intent intent){ReminderScheduler.scheduleNext(context);}
}
