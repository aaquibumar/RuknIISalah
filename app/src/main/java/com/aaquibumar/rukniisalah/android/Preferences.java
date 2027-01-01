package com.aaquibumar.rukniisalah.android;

import android.content.Context;
import android.content.SharedPreferences;
import java.time.*;
import java.util.*;
import static com.aaquibumar.rukniisalah.android.PrayerEngine.*;

final class Preferences {
    final SharedPreferences p;
    Preferences(Context ctx){p=ctx.getSharedPreferences("rukn_local_v1",Context.MODE_PRIVATE);}
    String str(String k,String v){return p.getString(k,v);}
    int num(String k,int v){return p.getInt(k,v);}
    boolean bool(String k,boolean v){return p.getBoolean(k,v);}
    void set(String k,String v){p.edit().putString(k,v).apply();}
    void set(String k,int v){p.edit().putInt(k,v).apply();}
    void set(String k,boolean v){p.edit().putBoolean(k,v).apply();}
    boolean locationConfirmed(){return bool("confirmed",false);}
    Place place(){
        try{return new Place(str("city",CITIES[0].name),Double.parseDouble(str("lat",Double.toString(CITIES[0].lat))),Double.parseDouble(str("lon",Double.toString(CITIES[0].lon))),str("zone",CITIES[0].zone.getId()));}
        catch(Exception e){return CITIES[0];}
    }
    void place(Place loc){
        p.edit().putString("city",loc.name).putString("lat",Double.toString(loc.lat)).putString("lon",Double.toString(loc.lon)).putString("zone",loc.zone.getId()).putBoolean("confirmed",true).apply();
    }
    Config config(){
        EnumMap<Prayer,Integer> offsets=new EnumMap<>(Prayer.class);for(Prayer q:Prayer.values())offsets.put(q,num("offset_"+q.name(),0));
        return new Config(place(),Method.values()[Math.max(0,Math.min(num("method",0),Method.values().length-1))],bool("hanafi",true),num("season",0),num("buffer",5),offsets);
    }
    String status(LocalDate day,Prayer prayer){return str("track_"+day+"_"+prayer.name(),"Not recorded");}
    void status(LocalDate day,Prayer prayer,String status){set("track_"+day+"_"+prayer.name(),status);}
    int outstanding(){
        int balance=0;for(Map.Entry<String,?> e:p.getAll().entrySet())if(e.getKey().startsWith("track_")&&"Qaza pending".equals(e.getValue()))balance++;
        return balance+Math.max(0,num("historicalQaza",0));
    }
    boolean alert(Prayer q){return q!=Prayer.SUNRISE&&bool("alert_"+q.name(),q.farz);}
    ZonedDateTime congregation(Event e, String key){
        int mode=num(key+"_mode_"+e.prayer.name(),0);
        if(mode==0||e.start==null)return null;
        if(mode==1){if(key.equals("jamaat"))return e.start.plusMinutes(num(key+"_offset_"+e.prayer.name(),15)); ZonedDateTime jamaat=congregation(e,"jamaat"); if(jamaat==null)return null; return jamaat.minusMinutes(num(key+"_offset_"+e.prayer.name(),10));}
        int min=num(key+"_fixed_"+e.prayer.name(),0);
        return e.start.toLocalDate().atStartOfDay().plusMinutes(min).atZone(e.start.getZone());
    }
}
