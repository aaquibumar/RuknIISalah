package com.aaquibumar.rukniisalah.android;

import android.appwidget.*;
import android.content.*;
import android.widget.RemoteViews;
import java.time.*;
import static com.aaquibumar.rukniisalah.android.PrayerEngine.*;

public final class PrayerWidget extends AppWidgetProvider {
    @Override public void onUpdate(Context c,AppWidgetManager m,int[] ids){for(int id:ids)update(c,m,id);}
    static void updateAll(Context c){
        AppWidgetManager m=AppWidgetManager.getInstance(c);
        for(int id:m.getAppWidgetIds(new ComponentName(c,PrayerWidget.class)))update(c,m,id);
    }
    static void update(Context c,AppWidgetManager m,int id){
        Preferences p=new Preferences(c);Event next=p.locationConfirmed()?next(Instant.now(),p.config()):null;
        RemoteViews v=new RemoteViews(c.getPackageName(),R.layout.prayer_widget);
        v.setTextViewText(R.id.widget_prayer,next==null?"Choose location":next.prayer.title+" · "+time(next.start));
        v.setTextViewText(R.id.widget_time,next==null?"Open Rukn II to configure":p.place().name+"  ·  Next prayer");
        v.setOnClickPendingIntent(R.id.widget_root,ReminderScheduler.launch(c));m.updateAppWidget(id,v);
    }
}
