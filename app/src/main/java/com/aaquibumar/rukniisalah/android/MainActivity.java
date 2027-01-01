package com.aaquibumar.rukniisalah.android;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.hardware.*;
import android.location.*;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.*;
import android.provider.MediaStore;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.time.*;
import java.time.chrono.HijrahDate;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoField;
import java.util.*;
import java.util.concurrent.*;
import static com.aaquibumar.rukniisalah.android.PrayerEngine.*;

public final class MainActivity extends Activity implements SensorEventListener {
    static final int REQ_LOCATION=9, REQ_NOTIFICATIONS=10, REQ_AUDIO_FAJR=11, REQ_AUDIO_STANDARD=12;
    private Preferences prefs; private LinearLayout root,body; private ScrollView scroll;
    private int tab=0; private boolean dark,hijriMonth=false; private LocalDate tracked,tableDate,renderDay;
    private TextView countdown; private Event currentNext; private CompassView compass; private TextView compassCaption;
    private final Handler main=new Handler(Looper.getMainLooper());private final ExecutorService worker=Executors.newSingleThreadExecutor();
    private SensorManager sensors; private Sensor rotation; private boolean headingKnown=false; private float heading=0; private int headingAccuracy=SensorManager.SENSOR_STATUS_UNRELIABLE;
    private MediaPlayer player; private boolean requestingLocation=false; private CancellationSignal locationCancel; private int locationEpoch;
    private int bg,surface,ink,muted,accent,line,hero,cream=Color.rgb(234,216,187);
    private final Runnable ticker=new Runnable(){@Override public void run(){if(tab==0&&countdown!=null&&currentNext!=null){
        Instant now=Instant.now();if(!currentNext.start.toInstant().isAfter(now)||!now.atZone(prefs.place().zone).toLocalDate().equals(renderDay))render(false);else countdown.setText(remaining(now,currentNext.start.toInstant()));
    }main.postDelayed(this,1000);}};

    @Override public void onCreate(Bundle b){
        super.onCreate(b);if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);prefs=new Preferences(this);sensors=getSystemService(SensorManager.class);rotation=sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR);
        tracked=today();tableDate=today();ReminderScheduler.ensureChannels(this);render(false);ReminderScheduler.scheduleNext(this);
    }
    @Override public void onResume(){super.onResume();if(tab==2)startCompass();main.removeCallbacks(ticker);main.post(ticker);ReminderScheduler.scheduleNext(this);if(tab==4)render(true);}
    @Override public void onPause(){super.onPause();sensors.unregisterListener(this);main.removeCallbacks(ticker);stopAudio();}
    @Override public void onDestroy(){super.onDestroy();main.removeCallbacksAndMessages(null);if(locationCancel!=null)locationCancel.cancel();worker.shutdownNow();stopAudio();}
    @Override public void onConfigurationChanged(Configuration c){super.onConfigurationChanged(c);render(true);}
    private LocalDate today(){return LocalDate.now(prefs.place().zone);}
    private int dp(float v){return Math.round(v*getResources().getDisplayMetrics().density);}
    private void palette(){
        int mode=prefs.num("theme",0);dark=mode==2||(mode==0&&(getResources().getConfiguration().uiMode&Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES);
        bg=Color.parseColor(dark?"#102849":"#F7F3EB");surface=Color.parseColor(dark?"#203B57":"#FFFFFF");
        ink=Color.parseColor(dark?"#F1E3CA":"#102849");muted=Color.parseColor(dark?"#B7C5D2":"#746B5D");
        accent=Color.parseColor(dark?"#EAD8BB":"#8B7049");line=Color.parseColor(dark?"#486079":"#E8E3DA");hero=Color.parseColor("#183453");
        getWindow().setStatusBarColor(bg);getWindow().setNavigationBarColor(bg);
        int flags=dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;getWindow().getDecorView().setSystemUiVisibility(flags);
    }
    private GradientDrawable rounded(int color,int r){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(r));return d;}
    private GradientDrawable outlined(int color,int r,int border){GradientDrawable d=rounded(color,r);d.setStroke(dp(1),border);return d;}
    private LinearLayout col(){LinearLayout l=new LinearLayout(this);l.setOrientation(LinearLayout.VERTICAL);return l;}
    private LinearLayout row(){LinearLayout l=new LinearLayout(this);l.setOrientation(LinearLayout.HORIZONTAL);l.setGravity(Gravity.CENTER_VERTICAL);return l;}
    private TextView label(String text,float size,int color,boolean bold){
        TextView t=new TextView(this);t.setText(text);t.setTextSize(size);t.setTextColor(color);t.setFontFeatureSettings("tnum");
        if(bold)t.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));t.setIncludeFontPadding(true);return t;
    }
    private TextView serif(String s,float size,int color){TextView t=label(s,size,color,false);t.setTypeface(Typeface.create("serif",Typeface.NORMAL));return t;}
    private void space(LinearLayout p,int h){View v=new View(this);p.addView(v,new LinearLayout.LayoutParams(-1,dp(h)));}
    private void line(LinearLayout p){View v=new View(this);v.setBackgroundColor(line);p.addView(v,new LinearLayout.LayoutParams(-1,dp(1)));}
    private void add(LinearLayout p,View v){p.addView(v,new LinearLayout.LayoutParams(-1,-2));}
    private void weight(LinearLayout p,View v){p.addView(v,new LinearLayout.LayoutParams(0,-2,1));}
    private LinearLayout card(){LinearLayout c=col();c.setPadding(dp(16),dp(14),dp(16),dp(14));c.setBackground(outlined(surface,20,line));return c;}
    private TextView action(String text,Runnable onClick){
        TextView b=label(text,14,ink,true);b.setGravity(Gravity.CENTER);b.setMinHeight(dp(48));b.setPadding(dp(12),dp(10),dp(12),dp(10));b.setBackground(outlined(surface,14,line));
        b.setOnClickListener(v->onClick.run());b.setFocusable(true);return b;
    }
    private TextView primary(String text,Runnable onClick){TextView b=action(text,onClick);b.setTextColor(dark?hero:Color.WHITE);b.setBackground(rounded(dark?cream:hero,14));return b;}
    private void section(String s){space(body,22);add(body,label(s,20,ink,true));space(body,10);}
    private void note(String s){TextView t=label(s,13,muted,false);t.setLineSpacing(dp(2),1);add(body,t);space(body,10);}
    private void render(boolean preserve){
        if(isFinishing()||isDestroyed())return;int prior=preserve&&scroll!=null?scroll.getScrollY():0;palette();countdown=null;compass=null;compassCaption=null;
        root=col();root.setBackgroundColor(bg);
        root.setOnApplyWindowInsetsListener((v,insets)->{
            if(Build.VERSION.SDK_INT>=30){android.graphics.Insets i=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());v.setPadding(i.left,i.top,i.right,i.bottom);}
            return insets;
        });
        scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setClipToPadding(false);scroll.setVerticalScrollBarEnabled(false);
        body=col();body.setPadding(dp(20),dp(14),dp(20),dp(22));scroll.addView(body,new ScrollView.LayoutParams(-1,-2));root.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        switch(tab){case 0->home();case 1->timetable();case 2->qibla();case 3->tracker();default->settings();}
        drawNav();setContentView(root);root.requestApplyInsets();scroll.post(()->scroll.scrollTo(0,prior));
    }
    private void drawNav(){
        LinearLayout nav=row();nav.setPadding(dp(5),dp(7),dp(5),dp(6));nav.setBackgroundColor(surface);
        String[] titles={"Today","Month","Qibla","Tracker","Settings"};String[] icons={"☀","▦","➤","✓","⚙"};
        for(int i=0;i<titles.length;i++){
            final int j=i;LinearLayout item=col();item.setGravity(Gravity.CENTER);item.setPadding(dp(3),dp(7),dp(3),dp(7));if(i==tab)item.setBackground(rounded(dark?Color.parseColor("#34516D"):Color.parseColor("#EFE9DE"),14));
            TextView ic=label(icons[i],22,i==tab?accent:muted,true);ic.setGravity(Gravity.CENTER);add(item,ic);
            TextView t=label(titles[i],11,i==tab?accent:muted,i==tab);t.setGravity(Gravity.CENTER);t.setSingleLine(true);add(item,t);
            item.setContentDescription(titles[i]+(i==tab?", selected":""));item.setFocusable(true);item.setOnClickListener(v->{if(tab==2)sensors.unregisterListener(this);tab=j;if(tab==2)startCompass();render(false);});
            nav.addView(item,new LinearLayout.LayoutParams(0,-2,1));
        }
        add(root,nav);
    }
    private void header(){
        LinearLayout r=row();ImageView icon=new ImageView(this);icon.setImageResource(R.drawable.ic_logo);icon.setContentDescription("Rukn II logo");r.addView(icon,new LinearLayout.LayoutParams(dp(58),dp(58)));
        LinearLayout words=col();words.setPadding(dp(9),0,0,0);TextView brand=serif("RUKN II",28,ink);brand.setLetterSpacing(0.05f);add(words,brand);
        TextView sub=label("S A L A H",11,accent,true);sub.setLetterSpacing(.15f);add(words,sub);weight(r,words);
        TextView gear=action("⚙",()->{tab=4;render(false);});gear.setTextSize(22);r.addView(gear,new LinearLayout.LayoutParams(dp(47),dp(47)));add(body,r);space(body,20);
    }
    private void pageTitle(String title,String subtitle){add(body,serif(title,34,ink));if(!subtitle.isEmpty())add(body,label(subtitle,14,muted,false));space(body,18);}
    private void home(){
        header();boolean ready=prefs.locationConfirmed();Place p=prefs.place();LocalDate day=today();renderDay=day;Config cfg=prefs.config();
        LinearLayout loc=card();LinearLayout top=row();TextView name=label(ready?"⌖  "+p.name:"⌖  Choose your location",16,accent,true);weight(top,name);addRight(top,label("›",25,accent,true));add(loc,top);loc.setOnClickListener(v->chooseLocation());loc.setContentDescription("Choose city or current location");add(body,loc);space(body,20);
        add(body,label(day.format(DateTimeFormatter.ofPattern("EEEE, d MMMM",Locale.ENGLISH)),23,ink,true));add(body,label(hijri(day),14,muted,false));space(body,20);
        LinearLayout h=col();h.setPadding(dp(20),dp(18),dp(20),dp(18));h.setBackground(outlined(hero,25,dark?line:hero));add(h,label("N E X T   P R A Y E R",12,cream,true));space(h,7);
        currentNext=ready?next(Instant.now(),cfg):null;
        if(currentNext!=null){
            LinearLayout title=row();LinearLayout names=col();add(names,serif(currentNext.prayer.title,40,cream));add(names,label(currentNext.prayer.arabic,20,cream,false));weight(title,names);
            TextView symbol=label(currentNext.prayer.symbol,38,cream,false);symbol.setGravity(Gravity.CENTER);symbol.setBackground(outlined(Color.parseColor("#2A4663"),32,Color.parseColor("#617488")));title.addView(symbol,new LinearLayout.LayoutParams(dp(66),dp(66)));add(h,title);space(h,17);
            View hr=new View(this);hr.setBackgroundColor(Color.parseColor("#59738C"));h.addView(hr,new LinearLayout.LayoutParams(-1,dp(1)));space(h,15);
            LinearLayout time=row();LinearLayout left=col();countdown=label(remaining(Instant.now(),currentNext.start.toInstant()),30,cream,true);countdown.setTypeface(Typeface.MONOSPACE);countdown.setSingleLine(true);add(left,countdown);add(left,label("Time remaining",12,cream,false));weight(time,left);
            LinearLayout right=col();TextView tm=label(PrayerEngine.time(currentNext.start),18,cream,true);tm.setGravity(Gravity.END);add(right,tm);TextView suffix=label(currentNext.start.toLocalDate().equals(day)?"Today":"Tomorrow",12,cream,false);suffix.setGravity(Gravity.END);add(right,suffix);time.addView(right,new LinearLayout.LayoutParams(-2,-2));add(h,time);
        }else{add(h,serif(ready?"Unavailable":"Assalamu Alaikum",ready?30:29,cream));space(h,8);add(h,label(ready?"Prayer time may be unavailable at this latitude.":"Select your city or use your phone’s location to calculate your daily prayers.",15,cream,false));if(!ready){space(h,14);TextView start=action("Set location",this::chooseLocation);start.setTextColor(hero);start.setBackground(rounded(cream,14));add(h,start);}}
        add(body,h);section("Today's prayers");
        if(ready){
            LinearLayout prayers=card();List<Event> dayEvents=schedule(day,cfg);for(Event e:dayEvents){
                LinearLayout r=row();r.setPadding(0,dp(9),0,dp(9));TextView symbol=label(e.prayer.symbol,25,accent,true);symbol.setGravity(Gravity.CENTER);symbol.setBackground(rounded(dark?Color.parseColor("#294762"):Color.parseColor("#F0EBE2"),12));r.addView(symbol,new LinearLayout.LayoutParams(dp(42),dp(44)));
                LinearLayout nm=col();nm.setPadding(dp(13),0,dp(6),0);add(nm,label(e.prayer.title,17,ink,true));add(nm,label(e.prayer.arabic,13,muted,false));weight(r,nm);
                LinearLayout times=col();String st=PrayerEngine.time(e.start);TextView tt=label(st,16,ink,true);tt.setGravity(Gravity.END);add(times,tt);
                if(e.end!=null){TextView end=label("until "+PrayerEngine.time(e.end),11,muted,false);end.setGravity(Gravity.END);add(times,end);}
                else if(prefs.bool("reminders",false)&&prefs.alert(e.prayer)){TextView alert=label("Reminder on",10,accent,false);alert.setGravity(Gravity.END);add(times,alert);}
                r.addView(times,new LinearLayout.LayoutParams(-2,-2));add(prayers,r);if(e.prayer!=Prayer.ISHA)line(prayers);
            }add(body,prayers);space(body,12);add(body,action("View monthly timetable",()->{tab=1;tableDate=today();render(false);}));
            section("Night & voluntary prayer guidance");LinearLayout extra=card();ZonedDateTime[] night=lastThird(day,cfg);
            add(extra,label("Tahajjud · final third of the night",15,ink,true));add(extra,label(night==null?"—":PrayerEngine.time(night[0])+" – "+PrayerEngine.time(night[1]),15,accent,false));space(extra,10);line(extra);space(extra,10);
            add(extra,label("Awabeen",15,ink,true));Event mag=get(dayEvents,Prayer.MAGHRIB),isha=get(dayEvents,Prayer.ISHA);add(extra,label("After Maghrib salah · before "+PrayerEngine.time(isha.start),14,muted,false));space(extra,10);line(extra);space(extra,10);add(extra,label("Zawal caution",15,ink,true));Event dh=get(dayEvents,Prayer.DHUHR);add(extra,label(dh.start==null?"—":"Around solar noon · Chasht ends "+Math.max(0,cfg.buffer)+" min before Dhuhr",14,muted,false));add(body,extra);space(body,8);note("Calculated estimates; local mosque guidance and moon sighting may differ. Voluntary prayer windows follow your settings.");
        }else note("Prayer times will appear after location setup. No precise location is required for manual city selection.");
        footer();
    }
    private void addRight(LinearLayout r,View v){r.addView(v,new LinearLayout.LayoutParams(-2,-2));}
    private void footer(){space(body,24);TextView text=label("Developed by Aaquib Umar\nfor the Sadaqah-e-Jariyah of Walidain\nصدقة جارية للوالدين",12,muted,false);text.setGravity(Gravity.CENTER);text.setLineSpacing(dp(2),1);add(body,text);space(body,8);}
    private void timetable(){
        pageTitle("Timetable",prefs.locationConfirmed()?prefs.place().name:"Choose a location first");
        if(!prefs.locationConfirmed()){add(body,primary("Choose location",this::chooseLocation));return;}
        LinearLayout toggles=row();TextView g=action("Gregorian",()->{hijriMonth=false;render(false);}),h=action("Hijri",()->{hijriMonth=true;render(false);});if(hijriMonth){h.setBackground(rounded(hero,14));h.setTextColor(cream);}else{g.setBackground(rounded(hero,14));g.setTextColor(cream);}weight(toggles,g);weight(toggles,h);add(body,toggles);space(body,12);
        LocalDate first;int days;String title;
        if(hijriMonth){try{HijrahDate hd=HijrahDate.from(tableDate).with(ChronoField.DAY_OF_MONTH,1);first=LocalDate.from(hd);days=hd.lengthOfMonth();title=hd.format(DateTimeFormatter.ofPattern("MMMM yyyy",Locale.ENGLISH))+" AH";}catch(Exception e){hijriMonth=false;render(false);return;}}
        else{first=tableDate.withDayOfMonth(1);days=first.lengthOfMonth();title=first.format(DateTimeFormatter.ofPattern("MMMM yyyy",Locale.ENGLISH));}
        LinearLayout month=row();addRight(month,action("‹",()->moveMonth(-1)));TextView t=label(title,18,ink,true);t.setGravity(Gravity.CENTER);weight(month,t);addRight(month,action("›",()->moveMonth(1)));add(body,month);space(body,12);
        HorizontalScrollView horizontal=new HorizontalScrollView(this);horizontal.setFillViewport(false);horizontal.setHorizontalScrollBarEnabled(true);LinearLayout grid=col();grid.setBackground(outlined(surface,16,line));grid.setPadding(dp(8),dp(5),dp(8),dp(5));horizontal.addView(grid,new HorizontalScrollView.LayoutParams(-2,-2));
        LinearLayout columns=row();cell(columns,"Date",82,true,accent);for(Prayer q:Prayer.values())cell(columns,q.title,90,true,accent);add(grid,columns);line(grid);
        Config cfg=prefs.config();for(int i=0;i<days;i++){LocalDate date=first.plusDays(i);LinearLayout rr=row();if(date.equals(today()))rr.setBackground(rounded(dark?Color.parseColor("#34516D"):Color.parseColor("#EEE4D3"),9));String dt=date.format(DateTimeFormatter.ofPattern("EEE d MMM",Locale.ENGLISH));cell(rr,dt,82,true,ink);for(Event q:schedule(date,cfg))cell(rr,q.end==null?time(q.start):time(q.start)+"\n"+time(q.end),90,false,ink);add(grid,rr);if(i<days-1)line(grid);}
        add(body,horizontal);space(body,10);note("Scroll sideways for all prayers. Ishraq and Chasht show start and end times. Hijri dates are calculated; local moon sighting may differ.");footer();
    }
    private void cell(LinearLayout r,String value,int width,boolean bold,int color){TextView t=label(value,12,color,bold);t.setGravity(Gravity.CENTER);t.setPadding(dp(4),dp(9),dp(4),dp(9));r.addView(t,new LinearLayout.LayoutParams(dp(width),-2));}
    private void moveMonth(int step){try{tableDate=hijriMonth?LocalDate.from(HijrahDate.from(tableDate).plus(step,java.time.temporal.ChronoUnit.MONTHS)):tableDate.plusMonths(step);render(false);}catch(Exception e){toast("Date unavailable");}}
    private void qibla(){
        pageTitle("Qibla","Direction towards Kaaba Shareef");
        if(!prefs.locationConfirmed()){add(body,primary("Choose location",this::chooseLocation));return;}
        Place p=prefs.place();double b=PrayerEngine.qibla(p);LinearLayout c=card();TextView title=label(p.name,15,accent,true);title.setGravity(Gravity.CENTER);add(c,title);compass=new CompassView(this,b);int height=Math.min(getResources().getDisplayMetrics().widthPixels-dp(72),dp(330));c.addView(compass,new LinearLayout.LayoutParams(-1,Math.max(dp(200),height)));TextView bearing=serif(String.format(Locale.US,"%.0f°",b),38,ink);bearing.setGravity(Gravity.CENTER);add(c,bearing);compassCaption=label("",14,muted,false);compassCaption.setGravity(Gravity.CENTER);add(c,compassCaption);add(body,c);space(body,15);note("Hold your phone flat and rotate until the Kaaba marker aligns with the top of the compass. Keep away from magnetic cases and metal. If your phone has no compass, use the true-north bearing shown above.");updateCompass();footer();
    }
    private void startCompass(){if(rotation!=null)sensors.registerListener(this,rotation,SensorManager.SENSOR_DELAY_UI);}
    @Override public void onSensorChanged(SensorEvent e){if(e.sensor.getType()!=Sensor.TYPE_ROTATION_VECTOR)return;float[] rm=new float[9],out=new float[9],angles=new float[3];
        SensorManager.getRotationMatrixFromVector(rm,e.values);int display=getWindowManager().getDefaultDisplay().getRotation();
        int x=SensorManager.AXIS_X,y=SensorManager.AXIS_Y;if(display==Surface.ROTATION_90){x=SensorManager.AXIS_Y;y=SensorManager.AXIS_MINUS_X;}else if(display==Surface.ROTATION_180){x=SensorManager.AXIS_MINUS_X;y=SensorManager.AXIS_MINUS_Y;}else if(display==Surface.ROTATION_270){x=SensorManager.AXIS_MINUS_Y;y=SensorManager.AXIS_X;}
        if(SensorManager.remapCoordinateSystem(rm,x,y,out))rm=out;SensorManager.getOrientation(rm,angles);
        Place p=prefs.place();GeomagneticField f=new GeomagneticField((float)p.lat,(float)p.lon,0,System.currentTimeMillis());
        heading=(float)((Math.toDegrees(angles[0])+f.getDeclination()+360)%360);headingKnown=true;headingAccuracy=e.accuracy;updateCompass();
    }
    @Override public void onAccuracyChanged(Sensor sensor,int accuracy){headingAccuracy=accuracy;updateCompass();}
    private void updateCompass(){if(compass==null||compassCaption==null)return;compass.invalidate();if(!headingKnown){compassCaption.setText(rotation==null?"Compass sensor unavailable · true-north bearing":"Waiting for compass…");return;}
        double diff=Math.abs(((PrayerEngine.qibla(prefs.place())-heading+540)%360)-180);compassCaption.setText(headingAccuracy==SensorManager.SENSOR_STATUS_UNRELIABLE?"Compass accuracy low · move phone in a figure eight":diff<=8?"Aligned towards Kaaba Shareef":String.format(Locale.US,"Heading %.0f° · adjust %.0f°",heading,diff));}
    private final class CompassView extends View {
        final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);final double bearing;CompassView(Context c,double b){super(c);bearing=b;setContentDescription("Qibla bearing "+Math.round(b)+" degrees from true north");}
        @Override protected void onDraw(Canvas c){super.onDraw(c);float cx=getWidth()/2f,cy=getHeight()/2f,r=Math.min(cx,cy)-dp(21);if(r<=0)return;paint.setStyle(Paint.Style.FILL);paint.setColor(dark?Color.parseColor("#18334F"):Color.parseColor("#F7F3EB"));c.drawCircle(cx,cy,r,paint);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(dp(1.5f));paint.setColor(line);c.drawCircle(cx,cy,r,paint);c.drawCircle(cx,cy,r*.75f,paint);paint.setStyle(Paint.Style.FILL);
            for(int d=0;d<360;d+=10){double a=Math.toRadians(d-(headingKnown?heading:0));float sin=(float)Math.sin(a),cos=(float)Math.cos(a);paint.setColor(d%90==0?accent:muted);paint.setStrokeWidth(dp(d%90==0?2:1));float len=d%90==0?dp(12):dp(5);c.drawLine(cx+sin*(r-dp(4)),cy-cos*(r-dp(4)),cx+sin*(r-len-dp(4)),cy-cos*(r-len-dp(4)),paint);}
            String[] card={"N","E","S","W"};paint.setTextSize(dp(15));paint.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));paint.setTextAlign(Paint.Align.CENTER);
            for(int i=0;i<4;i++){double a=Math.toRadians(i*90-(headingKnown?heading:0));paint.setColor(i==0?accent:muted);c.drawText(card[i],cx+(float)Math.sin(a)*(r-dp(23)),cy-(float)Math.cos(a)*(r-dp(23))+dp(5),paint);}
            double a=Math.toRadians(bearing-(headingKnown?heading:0));float x=cx+(float)Math.sin(a)*r*.60f,y=cy-(float)Math.cos(a)*r*.60f;paint.setColor(accent);paint.setStrokeWidth(dp(5));paint.setStrokeCap(Paint.Cap.ROUND);c.drawLine(cx,cy,x,y,paint);c.drawCircle(cx,cy,dp(8),paint);
            float side=dp(24);paint.setColor(Color.parseColor("#171717"));c.drawRoundRect(x-side/2,y-side/2,x+side/2,y+side/2,dp(3),dp(3),paint);paint.setColor(Color.parseColor("#C4A86B"));c.drawRect(x-side/2,y-side*.23f,x+side/2,y-side*.05f,paint);paint.setColor(cream);c.drawRect(x+side*.15f,y+side*.10f,x+side*.30f,y+side*.40f,paint);
            paint.setColor(ink);paint.setStrokeWidth(dp(2));c.drawLine(cx,cy-r-dp(4),cx,cy-r-dp(14),paint);
        }
    }
    private void tracker(){
        pageTitle("Salah tracker","Record each prayer and manage your Qaza");
        LinearLayout summary=card();add(summary,label("QAZA OUTSTANDING",12,accent,true));add(summary,serif(Integer.toString(prefs.outstanding()),42,ink));add(summary,label("Pending recorded prayers + historical balance",13,muted,false));space(summary,10);add(summary,action("Manage historical balance",()->numberDialog("Historical Qaza balance","Number of previously missed prayers",prefs.num("historicalQaza",0),0,100000,v->{prefs.set("historicalQaza",v);render(true);})));add(body,summary);space(body,16);
        LinearLayout nav=row();addRight(nav,action("‹",()->{tracked=tracked.minusDays(1);render(false);}));TextView date=label(tracked.equals(today())?"Today":tracked.format(DateTimeFormatter.ofPattern("d MMM yyyy",Locale.ENGLISH)),18,ink,true);date.setGravity(Gravity.CENTER);weight(nav,date);addRight(nav,action("›",()->{if(tracked.isBefore(today())){tracked=tracked.plusDays(1);render(false);}}));add(body,nav);space(body,10);add(body,action("Jump to date",()->new DatePickerDialog(this,(view,y,m,d)->{LocalDate chosen=LocalDate.of(y,m+1,d);if(!chosen.isAfter(today())){tracked=chosen;render(false);}},tracked.getYear(),tracked.getMonthValue()-1,tracked.getDayOfMonth()).show()));space(body,12);
        LinearLayout c=card();String[] states={"Not recorded","Prayed","Jamaat","Qaza pending","Qaza completed"};
        for(Prayer p:Prayer.values())if(p.farz){LinearLayout rr=row();LinearLayout nm=col();add(nm,label(p.title,17,ink,true));add(nm,label(p.arabic,13,muted,false));weight(rr,nm);String status=prefs.status(tracked,p);TextView b=action(status,()->choose("Record "+p.title,states,Arrays.asList(states).indexOf(status),i->{prefs.status(tracked,p,states[i]);render(true);}));b.setTextColor(status.equals("Qaza pending")?Color.parseColor(dark?"#F6AF9B":"#A34F37"):accent);rr.addView(b,new LinearLayout.LayoutParams(-2,-2));add(c,rr);space(c,8);if(p!=Prayer.ISHA){line(c);space(c,8);}}
        add(body,c);space(body,12);note("Records remain on this device. Mark missed Farz prayers as Qaza pending, then update to Qaza completed when made up. Changing a record does not auto-mark any other prayer.");footer();
    }
    private void setting(LinearLayout c,String title,String value,Runnable click){
        LinearLayout r=row();r.setPadding(0,dp(11),0,dp(11));TextView t=label(title,15,ink,false);weight(r,t);TextView v=label(value+"  ›",13,accent,true);v.setGravity(Gravity.END);v.setMaxWidth(dp(185));addRight(r,v);add(c,r);r.setFocusable(true);r.setOnClickListener(w->click.run());line(c);
    }
    private void toggle(LinearLayout c,String title,String key,boolean fallback,Runnable changed){
        LinearLayout r=row();r.setPadding(0,dp(5),0,dp(5));TextView t=label(title,15,ink,false);weight(r,t);Switch sw=new Switch(this);sw.setChecked(prefs.bool(key,fallback));sw.setContentDescription(title);r.addView(sw,new LinearLayout.LayoutParams(-2,-2));sw.setOnCheckedChangeListener((button,isChecked)->{prefs.set(key,isChecked);changed.run();});add(c,r);line(c);
    }
    private void prefsChanged(){ReminderScheduler.scheduleNext(this);render(true);}
    private void notifyPermission(){
        if(Build.VERSION.SDK_INT>=33&&!ReminderScheduler.permitted(this)){requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS},REQ_NOTIFICATIONS);}
    }
    private void settings(){
        pageTitle("Settings","Personalize your prayer companion");
        section("Location");LinearLayout location=card();setting(location,"Selected",prefs.locationConfirmed()?prefs.place().name:"Not selected",this::chooseLocation);
        setting(location,"Choose city","Search",this::searchCity);setting(location,"Use phone location","GPS",this::requestLocation);setting(location,"Time zone",prefs.place().zone.getId(),()->selectZone(prefs.place(),prefs.locationConfirmed()));add(body,location);
        section("Prayer calculation");LinearLayout calc=card();Config cfg=prefs.config();
        String[] methods=Arrays.stream(Method.values()).map(m->m.title).toArray(String[]::new);
        setting(calc,"Calculation method",cfg.method.title,()->choose("Calculation method",methods,cfg.method.ordinal(),i->{prefs.set("method",i);prefsChanged();}));
        setting(calc,"Asr method",cfg.hanafi?"Hanafi (2 shadows)":"Standard",()->choose("Asr method",new String[]{"Hanafi (2 shadows)","Standard (1 shadow)"},cfg.hanafi?0:1,i->{prefs.set("hanafi",i==0);prefsChanged();}));
        setting(calc,"Time adjustments","Minutes",this::adjustments);
        String[] seasons={"Automatic","Summer · 9:00 AM","Winter · 10:00 AM"};setting(calc,"Ishraq cutoff",seasons[Math.max(0,Math.min(cfg.season,2))],()->choose("Ishraq season",seasons,cfg.season,i->{prefs.set("season",i);prefsChanged();}));
        setting(calc,"Chasht end buffer",cfg.buffer+" min",()->numberDialog("Chasht ends before Dhuhr","Minutes of precaution before Dhuhr",cfg.buffer,0,30,v->{prefs.set("buffer",v);prefsChanged();}));add(body,calc);space(body,7);note("Automatic season follows local civil months: April–October north; October–April south. Confirm times with your mosque.");
        section("Prayer notifications");LinearLayout notifications=card();toggle(notifications,"Enable prayer reminders","reminders",false,()->{notifyPermission();prefsChanged();});
        for(Prayer p:Prayer.values())if(p!=Prayer.SUNRISE)toggle(notifications,p.title,"alert_"+p.name(),p.farz,()->ReminderScheduler.scheduleNext(this));
        toggle(notifications,"Silent alerts","silent",false,()->ReminderScheduler.scheduleNext(this));
        setting(notifications,"Notification permission",ReminderScheduler.permitted(this)?"Allowed":"Required",()->{if(Build.VERSION.SDK_INT>=33&&!ReminderScheduler.permitted(this))notifyPermission();else openNotificationSettings();});
        if(Build.VERSION.SDK_INT>=31)setting(notifications,"Alarm timing",ReminderScheduler.exact(this)?"Precise":"Approximate",()->{if(!ReminderScheduler.exact(this))try{startActivity(new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,Uri.parse("package:"+getPackageName())));}catch(Exception e){toast("Open system alarm permission settings.");}else toast("Exact alarm permission is enabled.");});
        setting(notifications,"Test notification","Send",()->{notifyPermission();ReminderScheduler.test(this);toast("If allowed, a test notification has been sent.");});
        toggle(notifications,"Next prayer notification","ongoing",false,()->{notifyPermission();ReminderScheduler.scheduleNext(this);});add(body,notifications);space(body,7);note("Android may delay alerts without precise alarm permission, and battery restrictions or Do Not Disturb can affect delivery. The optional countdown is an ongoing notification, not Dynamic Island.");
        section("Adhan sound");LinearLayout audio=card();
        setting(audio,"Fajr recording",prefs.str("audioTitle_fajr","Default sound"),()->pickAudio(true));
        setting(audio,"Preview Fajr","Play / stop",()->preview("fajr"));
        setting(audio,"Other prayers",prefs.str("audioTitle_standard","Default sound"),()->pickAudio(false));
        setting(audio,"Preview standard","Play / stop",()->preview("standard"));
        setting(audio,"Fajr notification sound","Android settings",()->channelSettings("fajr"));
        setting(audio,"Other prayer sound","Android settings",()->channelSettings("standard"));
        setting(audio,"Reset recordings","Default",()->new AlertDialog.Builder(this,dialogTheme()).setTitle("Reset audio choices?").setMessage("This restores the app’s default notification sounds. Imported files saved in your device Notifications folder will remain.").setNegativeButton("Cancel",null).setPositiveButton("Reset",(d,w)->{stopAudio();for(String key:new String[]{"fajr","standard"}){prefs.set("audio_"+key,"");prefs.set("audioTitle_"+key,"Default sound");prefs.set("tone_"+key,"");prefs.set("soundVersion_"+key,"default");}prefsChanged();}).show());
        add(body,audio);space(body,7);note("Choose recordings you own or have permission to use. Fajr is separate from standard Adhan. Android controls notification playback length. Online audio downloads are not included in this first Android preview.");
        section("Jamaat and Iqamah");LinearLayout cong=card();toggle(cong,"Congregation reminders","congregation",false,()->{notifyPermission();prefsChanged();});
        for(Prayer q:Prayer.values())if(q.farz)setting(cong,q.title,"Configure",()->congregationDialog(q));add(body,cong);space(body,7);note("Choose fixed mosque clock times or offsets after each prayer. Verify timings with your mosque.");
        section("Appearance");LinearLayout appearance=card();String[] themes={"System","Light","Dark"};setting(appearance,"Theme",themes[Math.max(0,Math.min(prefs.num("theme",0),2))],()->choose("Appearance",themes,prefs.num("theme",0),i->{prefs.set("theme",i);render(true);}));add(body,appearance);
        section("About");LinearLayout about=card();add(about,label("Rukn II: Salah · Android preview 0.1.0",15,ink,true));space(about,8);add(about,label("No account, ads or analytics. Your tracker, location selection and preferences stay in local storage. City search and reverse geocoding may contact Android’s location provider.",13,muted,false));space(about,10);add(about,action("Privacy and source",()->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse("https://github.com/aaquibumar/RuknIISalah/tree/android-preview")));}catch(Exception e){toast("No browser available");}}));add(body,about);footer();
    }
    private void adjustments(){
        String[] labels=Arrays.stream(Prayer.values()).filter(q->q!=Prayer.ISHRAQ&&q!=Prayer.CHASHT).map(q->q.title+"  ("+prefs.num("offset_"+q.name(),0)+" min)").toArray(String[]::new);
        Prayer[] ps=Arrays.stream(Prayer.values()).filter(q->q!=Prayer.ISHRAQ&&q!=Prayer.CHASHT).toArray(Prayer[]::new);
        choose("Prayer adjustments",labels,-1,i->{Prayer q=ps[i];numberDialog(q.title,"Minutes added (negative means earlier)",prefs.num("offset_"+q.name(),0),-60,60,v->{prefs.set("offset_"+q.name(),v);prefsChanged();});});
    }
    private void congregationDialog(Prayer q){
        choose(q.title+" reminders",new String[]{"Jamaat","Iqamah"},-1,i->{String key=i==0?"jamaat":"iqamah";String name=i==0?"Jamaat":"Iqamah";
            choose(q.title+" "+name,new String[]{"Off",key.equals("jamaat")?"Minutes after prayer":"Minutes before Jamaat","Fixed mosque time"},prefs.num(key+"_mode_"+q.name(),0),mode->{
                if(mode==0){prefs.set(key+"_mode_"+q.name(),0);prefsChanged();}
                else if(mode==1)numberDialog(q.title+" "+name,key.equals("jamaat")?"Minutes after the prayer begins":"Minutes before configured Jamaat",prefs.num(key+"_offset_"+q.name(),i==0?15:10),0,180,v->{prefs.set(key+"_offset_"+q.name(),v);prefs.set(key+"_mode_"+q.name(),1);prefsChanged();});
                else {int mins=prefs.num(key+"_fixed_"+q.name(),720);new TimePickerDialog(this,(view,h,m)->{prefs.set(key+"_fixed_"+q.name(),h*60+m);prefs.set(key+"_mode_"+q.name(),2);prefsChanged();},mins/60,mins%60,false).show();}
            });
        });
    }
    private int dialogTheme(){return dark?android.R.style.Theme_Material_Dialog_Alert:android.R.style.Theme_Material_Light_Dialog_Alert;}
    private interface Choice {void chosen(int value);}
    private void choose(String title,String[] choices,int checked,Choice onSelect){new AlertDialog.Builder(this,dialogTheme()).setTitle(title).setSingleChoiceItems(choices,checked,(d,i)->{d.dismiss();onSelect.chosen(i);}).setNegativeButton("Cancel",null).show();}
    private void numberDialog(String title,String hint,int current,int min,int max,Choice done){
        EditText value=new EditText(this);value.setText(String.valueOf(current));value.setSelectAllOnFocus(true);value.setHint(hint);value.setInputType(android.text.InputType.TYPE_CLASS_NUMBER|(min<0?android.text.InputType.TYPE_NUMBER_FLAG_SIGNED:0));LinearLayout wrap=col();wrap.setPadding(dp(24),dp(8),dp(24),0);add(wrap,value);
        AlertDialog dialog=new AlertDialog.Builder(this,dialogTheme()).setTitle(title).setMessage(hint+" ("+min+" to "+max+")").setView(wrap).setNegativeButton("Cancel",null).setPositiveButton("Save",null).create();
        dialog.setOnShowListener(d->dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{try{int n=Integer.parseInt(value.getText().toString().trim());if(n<min||n>max)throw new NumberFormatException();dialog.dismiss();done.chosen(n);}catch(Exception e){value.setError("Enter a number from "+min+" to "+max);}}));dialog.show();
    }
    private void chooseLocation(){new AlertDialog.Builder(this,dialogTheme()).setTitle("Choose location").setItems(new String[]{"Use phone location","Search city or landmark","Choose a saved city"},(d,i)->{if(i==0)requestLocation();else if(i==1)searchCity();else presets();}).setNegativeButton("Cancel",null).show();}
    private void presets(){String[] labels=Arrays.stream(CITIES).map(p->p.name).toArray(String[]::new);choose("Select city",labels,-1,i->savePlace(CITIES[i]));}
    private void savePlace(Place p){prefs.place(p);tracked=today();tableDate=today();toast("Location: "+p.name);prefsChanged();}
    private void searchCity(){
        EditText field=new EditText(this);field.setSingleLine(true);field.setHint("City, postal code or landmark");LinearLayout wrap=col();wrap.setPadding(dp(24),dp(8),dp(24),0);add(wrap,field);
        AlertDialog dialog=new AlertDialog.Builder(this,dialogTheme()).setTitle("Search for a location").setView(wrap).setNegativeButton("Cancel",null).setNeutralButton("Saved cities",(d,w)->presets()).setPositiveButton("Search",null).create();
        dialog.setOnShowListener(d->dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{String query=field.getText().toString().trim();if(query.isEmpty()){field.setError("Enter a city or landmark");return;}dialog.dismiss();findCity(query);}));dialog.show();
    }
    private void findCity(String query){
        ArrayList<Place> preset=new ArrayList<>();for(Place p:CITIES)if(p.name.toLowerCase(Locale.ROOT).contains(query.toLowerCase(Locale.ROOT)))preset.add(p);
        if(!preset.isEmpty()){choose("Select city",preset.stream().map(p->p.name).toArray(String[]::new),-1,i->savePlace(preset.get(i)));return;}
        if(!Geocoder.isPresent()){toast("Search provider unavailable. Choose a saved city or use GPS.");presets();return;}
        toast("Searching…");worker.execute(()->{
            List<Address> results;try{results=new Geocoder(this,Locale.ENGLISH).getFromLocationName(query,7);}catch(Exception e){results=Collections.emptyList();}
            List<Address> choices=new ArrayList<>();if(results!=null)for(Address a:results)if(a.hasLatitude()&&a.hasLongitude())choices.add(a);
            main.post(()->{if(isDestroyed()||isFinishing())return;if(choices.isEmpty()){toast("No result. Try a different city or use GPS.");return;}
                choose("Select location",choices.stream().map(a->a.getMaxAddressLineIndex()>=0?a.getAddressLine(0):locality(a,query)).toArray(String[]::new),-1,i->{Address a=choices.get(i);Place p=new Place(locality(a,query),a.getLatitude(),a.getLongitude(),zoneFor(a).getId());selectZone(p,true);});});
        });
    }
    private String locality(Address a,String fallback){
        String city=a.getLocality();if(city==null||city.trim().isEmpty())city=a.getSubAdminArea();if(city==null||city.trim().isEmpty())city=a.getSubLocality();if(city==null||city.trim().isEmpty())city=fallback;
        String region=a.getAdminArea();if("Uttar Pradesh".equalsIgnoreCase(region))region="U.P.";if(region==null||region.trim().isEmpty())region=a.getCountryName();
        return region==null||region.trim().isEmpty()||city.equalsIgnoreCase(region)?city:city+", "+region;
    }
    private ZoneId zoneFor(Address a){
        String code=a.getCountryCode();String id=switch(code==null?"":code.toUpperCase(Locale.ROOT)){case "IN"->"Asia/Kolkata";case "SA"->"Asia/Riyadh";case "QA"->"Asia/Qatar";case "AE"->"Asia/Dubai";case "PK"->"Asia/Karachi";case "BD"->"Asia/Dhaka";case "GB"->"Europe/London";default->ZoneId.systemDefault().getId();};return ZoneId.of(id);
    }
    private void selectZone(Place loc,boolean saveConfirmed){
        EditText edit=new EditText(this);edit.setSingleLine(true);edit.setText(loc.zone.getId());edit.setHint("IANA time zone, e.g. Asia/Kolkata");LinearLayout wrap=col();wrap.setPadding(dp(24),dp(8),dp(24),0);add(wrap,edit);
        AlertDialog dialog=new AlertDialog.Builder(this,dialogTheme()).setTitle("Confirm time zone").setMessage("Select the actual time zone of "+loc.name+". The suggested time zone may be the phone’s current zone.").setView(wrap).setNeutralButton("Browse zones",null).setNegativeButton("Cancel",null).setPositiveButton("Save",null).create();
        dialog.setOnShowListener(d->{dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{try{Place p=new Place(loc.name,loc.lat,loc.lon,edit.getText().toString().trim());dialog.dismiss();if(saveConfirmed)savePlace(p);else toast("Choose a city or phone location first.");}catch(Exception e){edit.setError("Enter a valid IANA zone ID");}});
            dialog.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener(v->{String[] zones=ZoneId.getAvailableZoneIds().stream().sorted().toArray(String[]::new);choose("Time zones",zones,Arrays.asList(zones).indexOf(edit.getText().toString()),i->edit.setText(zones[i]));});});dialog.show();
    }
    private void requestLocation(){
        if(checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)!=PackageManager.PERMISSION_GRANTED&&checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION,Manifest.permission.ACCESS_COARSE_LOCATION},REQ_LOCATION);return;}
        locate();
    }
    private void locate(){
        if(requestingLocation){toast("Already finding your location");return;}
        LocationManager manager=getSystemService(LocationManager.class);
        boolean fine=checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED;
        if(!fine&&checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)!=PackageManager.PERMISSION_GRANTED)return;
        try{
            String provider=null;if(fine&&manager.isProviderEnabled(LocationManager.GPS_PROVIDER))provider=LocationManager.GPS_PROVIDER;
            if(manager.isProviderEnabled(LocationManager.NETWORK_PROVIDER))provider=LocationManager.NETWORK_PROVIDER;
            if(provider==null){toast("Turn on Location or choose a city manually.");return;}
            requestingLocation=true;final int epoch=++locationEpoch;toast("Finding your location…");
            if(Build.VERSION.SDK_INT>=30){locationCancel=new CancellationSignal();manager.getCurrentLocation(provider,locationCancel,getMainExecutor(),l->{if(epoch==locationEpoch)handleLocation(l);});main.postDelayed(()->{if(requestingLocation&&epoch==locationEpoch){if(locationCancel!=null)locationCancel.cancel();requestingLocation=false;toast("Location timed out. Try again or choose a city.");}},25000);}
            else{
                LocationListener listener=new LocationListener(){@Override public void onLocationChanged(Location l){manager.removeUpdates(this);if(epoch==locationEpoch)handleLocation(l);}@Override public void onStatusChanged(String p,int s,Bundle b){}@Override public void onProviderEnabled(String p){}@Override public void onProviderDisabled(String p){}};
                manager.requestSingleUpdate(provider,listener,Looper.getMainLooper());main.postDelayed(()->{if(requestingLocation&&epoch==locationEpoch){manager.removeUpdates(listener);requestingLocation=false;toast("Location timed out. Choose a city or try again.");}},25000);
            }
        }catch(SecurityException|IllegalArgumentException e){requestingLocation=false;toast("Location unavailable. Choose a city manually.");}
    }
    private void handleLocation(Location l){
        if(!requestingLocation)return;requestingLocation=false;if(l==null){toast("Could not get a location. Please try again.");return;}
        worker.execute(()->{String name="Phone location";try{if(Geocoder.isPresent()){List<Address> a=new Geocoder(this,Locale.ENGLISH).getFromLocation(l.getLatitude(),l.getLongitude(),1);if(a!=null&&!a.isEmpty())name=locality(a.get(0),name);}}catch(Exception ignored){}
            Place p=new Place(name,l.getLatitude(),l.getLongitude(),ZoneId.systemDefault().getId());main.post(()->{if(!isDestroyed()&&!isFinishing())savePlace(p);});});
    }
    private void toast(String message){Toast.makeText(this,message,Toast.LENGTH_LONG).show();}
    @Override public void onRequestPermissionsResult(int request,String[] perms,int[] grants){super.onRequestPermissionsResult(request,perms,grants);if(request==REQ_LOCATION){if(checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED||checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED)locate();else toast("Location permission denied. Choose a city manually.");}
        if(request==REQ_NOTIFICATIONS){ReminderScheduler.scheduleNext(this);if(tab==4)render(true);}}
    private void openNotificationSettings(){try{startActivity(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,getPackageName()));}catch(Exception e){toast("Open Android notification settings for Rukn II.");}}
    private void channelSettings(String type){ReminderScheduler.ensureChannels(this);try{startActivity(new Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE,getPackageName()).putExtra(Settings.EXTRA_CHANNEL_ID,ReminderScheduler.channelId(prefs,type)));}catch(Exception e){openNotificationSettings();}}
    private void pickAudio(boolean fajr){
        stopAudio();Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("audio/*").addCategory(Intent.CATEGORY_OPENABLE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        try{startActivityForResult(i,fajr?REQ_AUDIO_FAJR:REQ_AUDIO_STANDARD);}catch(Exception e){toast("No audio picker available.");}
    }
    @Override protected void onActivityResult(int request,int result,Intent data){
        super.onActivityResult(request,result,data);if(result!=RESULT_OK||data==null||data.getData()==null||(request!=REQ_AUDIO_FAJR&&request!=REQ_AUDIO_STANDARD))return;
        Uri source=data.getData();String key=request==REQ_AUDIO_FAJR?"fajr":"standard";
        try{getContentResolver().takePersistableUriPermission(source,Intent.FLAG_GRANT_READ_URI_PERMISSION);}catch(Exception ignored){}
        toast("Importing recording…");worker.execute(()->{
            String name="Imported "+(key.equals("fajr")?"Fajr":"standard")+" Adhan";String mime=getContentResolver().getType(source);String ext=mime==null?"":switch(mime){case "audio/mpeg"->".mp3";case "audio/mp4","audio/x-m4a"->".m4a";case "audio/ogg","application/ogg"->".ogg";case "audio/wav","audio/x-wav"->".wav";case "audio/aac"->".aac";default->"";};
            Uri saved=null;
            if(Build.VERSION.SDK_INT>=29&&!ext.isEmpty()){
                try{
                    ContentValues cv=new ContentValues();cv.put(MediaStore.Audio.Media.DISPLAY_NAME,"Rukn II "+key+" "+System.currentTimeMillis()+ext);cv.put(MediaStore.Audio.Media.MIME_TYPE,mime);cv.put(MediaStore.Audio.Media.RELATIVE_PATH,"Notifications/Rukn II Salah");cv.put(MediaStore.Audio.Media.IS_NOTIFICATION,1);cv.put(MediaStore.Audio.Media.IS_PENDING,1);
                    saved=getContentResolver().insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,cv);if(saved==null)throw new IOException("Unable to save tone");
                    try(InputStream in=getContentResolver().openInputStream(source);OutputStream out=getContentResolver().openOutputStream(saved)){if(in==null||out==null)throw new IOException("Audio unavailable");byte[] buffer=new byte[8192];long bytes=0;int n;while((n=in.read(buffer))!=-1){bytes+=n;if(bytes>25L*1024*1024)throw new IOException("File too large");out.write(buffer,0,n);}if(bytes==0)throw new IOException("Empty recording");}
                    ContentValues ready=new ContentValues();ready.put(MediaStore.Audio.Media.IS_PENDING,0);getContentResolver().update(saved,ready,null,null);
                }catch(Exception e){if(saved!=null)try{getContentResolver().delete(saved,null,null);}catch(Exception ignored){}saved=null;}
            }
            Uri finalSaved=saved;main.post(()->{if(isDestroyed()||isFinishing())return;prefs.set("audio_"+key,(finalSaved==null?source:finalSaved).toString());prefs.set("audioTitle_"+key,name);
                if(finalSaved!=null){prefs.set("tone_"+key,finalSaved.toString());prefs.set("soundVersion_"+key,Long.toString(System.currentTimeMillis()));toast("Recording assigned to "+key+" notifications. Check Android sound settings.");}
                else {prefs.set("tone_"+key,"");prefs.set("soundVersion_"+key,Long.toString(System.currentTimeMillis()));toast("Recording saved for preview only. Select a notification sound in Android settings.");}prefsChanged();});
        });
    }
    private void stopAudio(){if(player!=null){try{player.release();}catch(Exception ignored){}player=null;}}
    private void preview(String key){
        if(player!=null){stopAudio();toast("Stopped");return;}String val=prefs.str("audio_"+key,"");if(val.isEmpty()){toast("Choose a recording first.");return;}
        try{player=new MediaPlayer();player.setDataSource(this,Uri.parse(val));player.setAudioAttributes(new android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA).build());player.setOnCompletionListener(m->stopAudio());player.setOnErrorListener((m,w,e)->{stopAudio();toast("Cannot play recording");return true;});player.setOnPreparedListener(m->{if(player==m)m.start();});player.prepareAsync();toast("Playing recording · tap again to stop");}catch(Exception e){stopAudio();toast("Could not open recording. Choose it again.");}
    }
}
