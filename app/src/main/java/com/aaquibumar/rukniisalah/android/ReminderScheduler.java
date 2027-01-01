package com.aaquibumar.rukniisalah.android;

import android.Manifest;
import android.app.*;
import android.appwidget.AppWidgetManager;
import android.content.*;
import android.content.pm.PackageManager;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import java.time.*;
import java.util.*;
import static com.aaquibumar.rukniisalah.android.PrayerEngine.*;

final class ReminderScheduler {
    static final String ALARM="com.aaquibumar.rukniisalah.android.PRAYER_ALARM";
    static final int ALARM_REQUEST=101, ONGOING_ID=102;
    static final class Reminder {
        final ZonedDateTime when; final String title, body, channel;
        Reminder(ZonedDateTime w,String t,String b,String c){when=w;title=t;body=b;channel=c;}
    }
    static boolean permitted(Context c){return Build.VERSION.SDK_INT<33||c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED;}
    static boolean exact(Context c){AlarmManager a=(AlarmManager)c.getSystemService(Context.ALARM_SERVICE);return Build.VERSION.SDK_INT<31||a.canScheduleExactAlarms();}
    static String channelId(Preferences p,String type){
        return ("fajr".equals(type)||"standard".equals(type))?type+"_"+p.str("soundVersion_"+type,"default"):type;
    }
    static void ensureChannels(Context c){
        Preferences p=new Preferences(c);NotificationManager nm=c.getSystemService(NotificationManager.class);
        for(String type:new String[]{"fajr","standard","voluntary","congregation","silent","next"}){
            String id=channelId(p,type);if(nm.getNotificationChannel(id)!=null)continue;
            String title=switch(type){case "fajr"->"Fajr Adhan";case "standard"->"Other Farz prayers";case "voluntary"->"Voluntary prayer reminders";case "congregation"->"Jamaat and Iqamah";case "silent"->"Silent prayer reminders";default->"Next prayer countdown";};
            boolean silent=type.equals("silent")||type.equals("next");
            NotificationChannel ch=new NotificationChannel(id,title,silent?NotificationManager.IMPORTANCE_LOW:NotificationManager.IMPORTANCE_DEFAULT);
            ch.setDescription(type.equals("next")?"Optional persistent next-prayer status":"Prayer reminder alerts");
            if(silent){ch.setSound(null,null);ch.enableVibration(false);}
            else{
                String selected=p.str("tone_"+type,"");Uri uri=selected.isEmpty()?RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION):Uri.parse(selected);
                ch.setSound(uri,new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build());
            }
            nm.createNotificationChannel(ch);
        }
    }
    static PendingIntent launch(Context c){
        return PendingIntent.getActivity(c,12,new Intent(c,MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT);
    }
    static List<Reminder> reminders(Preferences p,Instant center){
        List<Reminder> list=new ArrayList<>();if(!p.locationConfirmed()||!p.bool("reminders",false))return list;
        Config config=p.config();LocalDate day=center.atZone(config.place.zone).toLocalDate();boolean silent=p.bool("silent",false);
        for(int i=-1;i<=3;i++)for(Event e:schedule(day.plusDays(i),config)){
            if(e.start==null)continue;Prayer q=e.prayer;
            if(p.alert(q)){
                String type=q==Prayer.FAJR?"fajr":q.farz?"standard":"voluntary";
                list.add(new Reminder(e.start,q.title+" time",q.arabic+" · "+p.place().name,silent?"silent":type));
            }
            if(q.farz&&p.bool("congregation",false)){
                for(String key:new String[]{"jamaat","iqamah"}){
                    ZonedDateTime t=p.congregation(e,key);
                    if(t!=null)list.add(new Reminder(t,q.title+" "+(key.equals("jamaat")?"Jamaat":"Iqamah"),"Congregation reminder",silent?"silent":"congregation"));
                }
            }
        }
        list.sort(Comparator.comparing(x->x.when.toInstant()));return list;
    }
    static void scheduleNext(Context c){
        Preferences p=new Preferences(c);ensureChannels(c);
        AlarmManager am=(AlarmManager)c.getSystemService(Context.ALARM_SERVICE);
        Intent intent=new Intent(c,PrayerAlarmReceiver.class).setAction(ALARM);
        PendingIntent pending=PendingIntent.getBroadcast(c,ALARM_REQUEST,intent,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        am.cancel(pending);
        Instant now=Instant.now(), target=null;
        if(p.locationConfirmed()){
            for(Reminder r:reminders(p,now))if(r.when.toInstant().isAfter(now.plusSeconds(1))){target=r.when.toInstant();break;}
            // A next-prayer refresh also keeps widgets current even if alerts are off.
            Event next=next(now.plusSeconds(1),p.config());
            if(next!=null&&(target==null||next.start.toInstant().isBefore(target)))target=next.start.toInstant();
            if(target==null)target=now.plusSeconds(3600);
        }
        if(target!=null){
            long at=target.toEpochMilli();
            PendingIntent alarm=PendingIntent.getBroadcast(c,ALARM_REQUEST,intent.putExtra("when",at),PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
            try{if(exact(c))am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,alarm);else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,alarm);}
            catch(SecurityException e){am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,alarm);}
        }
        updateOngoing(c);PrayerWidget.updateAll(c);
    }
    static void fire(Context c,long scheduled){
        Instant now=Instant.now();Preferences p=new Preferences(c);ensureChannels(c);
        if(permitted(c)&&scheduled>0&&Math.abs(now.toEpochMilli()-scheduled)<Duration.ofHours(2).toMillis()){
            NotificationManager nm=c.getSystemService(NotificationManager.class);
            Instant due=Instant.ofEpochMilli(scheduled);
            // Exact timestamp matching avoids duplicate or unrelated missed alerts.
            for(Reminder r:reminders(p,due))if(Math.abs(r.when.toInstant().toEpochMilli()-scheduled)<1000){
                Notification n=new Notification.Builder(c,channelId(p,r.channel)).setSmallIcon(R.drawable.ic_notification).setContentTitle(r.title).setContentText(r.body)
                        .setContentIntent(launch(c)).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).build();
                nm.notify(1000+Math.abs((r.title+scheduled).hashCode()%100000),n);
            }
        }
        scheduleNext(c);
    }
    static void test(Context c){
        ensureChannels(c);if(!permitted(c))return;
        Preferences p=new Preferences(c);
        c.getSystemService(NotificationManager.class).notify(199,new Notification.Builder(c,channelId(p,p.bool("silent",false)?"silent":"standard"))
            .setSmallIcon(R.drawable.ic_notification).setContentTitle("Rukn II: Salah").setContentText("Prayer reminder test").setContentIntent(launch(c)).setAutoCancel(true).build());
    }
    static void updateOngoing(Context c){
        Preferences p=new Preferences(c);NotificationManager nm=c.getSystemService(NotificationManager.class);
        Event e=p.locationConfirmed()?next(Instant.now(),p.config()):null;
        if(!p.bool("ongoing",false)||!permitted(c)||e==null){nm.cancel(ONGOING_ID);return;}
        ensureChannels(c);
        Notification n=new Notification.Builder(c,channelId(p,"next")).setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Next: "+e.prayer.title+" · "+time(e.start)).setContentText(p.place().name)
            .setContentIntent(launch(c)).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(true)
            .setWhen(e.start.toInstant().toEpochMilli()).setUsesChronometer(true).setChronometerCountDown(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC).build();
        nm.notify(ONGOING_ID,n);
    }
}
