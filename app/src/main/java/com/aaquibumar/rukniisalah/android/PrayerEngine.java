package com.aaquibumar.rukniisalah.android;

import java.time.*;
import java.time.chrono.HijrahDate;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoField;
import java.util.*;

/** Offline approximation ported from the project's Swift prayer calculator. */
public final class PrayerEngine {
    public enum Prayer {
        FAJR("Fajr","الفجر","☀",true), SUNRISE("Sunrise","الشروق","☀",false),
        ISHRAQ("Ishraq","الإشراق","☀",false), CHASHT("Chasht","الضحى","☀",false),
        DHUHR("Dhuhr","الظهر","☀",true), ASR("Asr","العصر","◐",true),
        MAGHRIB("Maghrib","المغرب","◒",true), ISHA("Isha","العشاء","☾",true);
        public final String title, arabic, symbol;
        public final boolean farz;
        Prayer(String title,String arabic,String symbol,boolean farz){this.title=title;this.arabic=arabic;this.symbol=symbol;this.farz=farz;}
    }
    public enum Method {
        KARACHI("Karachi",18,18), MWL("Muslim World League",18,17), ISNA("ISNA",15,15), UMM_AL_QURA("Umm al-Qura",18.5,Double.NaN);
        public final String title; final double fajr,isha;
        Method(String title,double fajr,double isha){this.title=title;this.fajr=fajr;this.isha=isha;}
    }
    public static final class Place {
        public final String name; public final double lat,lon; public final ZoneId zone;
        public Place(String name,double lat,double lon,String zone){
            if(name==null || name.trim().isEmpty() || !Double.isFinite(lat) || !Double.isFinite(lon) || Math.abs(lat)>90 || Math.abs(lon)>180) throw new IllegalArgumentException("Invalid location");
            this.name=name;this.lat=lat;this.lon=lon;this.zone=ZoneId.of(zone);
        }
    }
    public static final Place[] CITIES={
        new Place("Barabanki, U.P.",26.943,81.194,"Asia/Kolkata"), new Place("Lucknow, U.P.",26.8467,80.9462,"Asia/Kolkata"),
        new Place("Hyderabad, India",17.385,78.4867,"Asia/Kolkata"), new Place("Delhi, India",28.6139,77.209,"Asia/Kolkata"),
        new Place("Mumbai, India",19.076,72.8777,"Asia/Kolkata"),new Place("Kolkata, India",22.5726,88.3639,"Asia/Kolkata"),
        new Place("Bengaluru, India",12.9716,77.5946,"Asia/Kolkata"), new Place("Makkah, Saudi Arabia",21.4225,39.8262,"Asia/Riyadh"),
        new Place("Madinah, Saudi Arabia",24.467,39.611,"Asia/Riyadh"),new Place("Dubai, UAE",25.2048,55.2708,"Asia/Dubai"),
        new Place("London, UK",51.5072,-0.1276,"Europe/London"),new Place("New York, USA",40.7128,-74.006,"America/New_York"),
        new Place("Karachi, Pakistan",24.8607,67.0011,"Asia/Karachi"),new Place("Dhaka, Bangladesh",23.8103,90.4125,"Asia/Dhaka"),
        new Place("Doha, Qatar",25.2854,51.531,"Asia/Qatar")
    };
    public static final class Config {
        public final Place place; public final Method method; public final boolean hanafi; public final int season,buffer; public final Map<Prayer,Integer> offsets;
        public Config(Place place, Method method, boolean hanafi, int season, int buffer, Map<Prayer,Integer> offsets) {
            this.place=place;this.method=method;this.hanafi=hanafi;this.season=season;this.buffer=Math.max(0,Math.min(buffer,30));this.offsets=offsets;
        }
    }
    public static final class Event {
        public final Prayer prayer; public final ZonedDateTime start,end;
        public Event(Prayer p,ZonedDateTime s,ZonedDateTime e){prayer=p;start=s;end=e;}
        public boolean available(){return start!=null;}
    }
    private static double rad(double n){return Math.toRadians(n);}
    private static double deg(double n){return Math.toDegrees(n);}
    private static double angle(double lat,double dec,double altitude) {
        double denominator=Math.cos(lat)*Math.cos(dec);
        if(Math.abs(denominator)<1e-10)return Double.NaN;
        double v=(Math.sin(rad(altitude))-Math.sin(lat)*Math.sin(dec))/denominator;
        return v < -1 || v > 1 || !Double.isFinite(v) ? Double.NaN : deg(Math.acos(v))*4;
    }
    private static ZonedDateTime at(LocalDate d,double minutes,ZoneId z) {
        if(!Double.isFinite(minutes)) return null;
        return d.atStartOfDay().plusMinutes(Math.round(minutes)).atZone(z);
    }
    public static int cutoffHour(LocalDate d,Config c){
        if(c.season==1)return 9; if(c.season==2)return 10;
        int m=d.getMonthValue(); boolean summer=c.place.lat>=0?(m>=4&&m<=10):(m>=10||m<=4);
        return summer?9:10;
    }
    public static List<Event> schedule(LocalDate date,Config c){
        double g=2*Math.PI/date.lengthOfYear()*(date.getDayOfYear()-1);
        double eq=229.18*(0.000075+0.001868*Math.cos(g)-0.032077*Math.sin(g)-0.014615*Math.cos(2*g)-0.040849*Math.sin(2*g));
        double dec=0.006918-0.399912*Math.cos(g)+0.070257*Math.sin(g)-0.006758*Math.cos(2*g)+0.000907*Math.sin(2*g)-0.002697*Math.cos(3*g)+0.00148*Math.sin(3*g);
        double lat=rad(c.place.lat);
        double solar=720-4*c.place.lon-eq+date.atTime(12,0).atZone(c.place.zone).getOffset().getTotalSeconds()/60.0;
        double rise=angle(lat,dec,-0.833);
        double asr=Math.abs(lat-dec)<Math.PI/2?angle(lat,dec,deg(Math.atan(1/((c.hanafi?2:1)+Math.tan(Math.abs(lat-dec)))))):Double.NaN;
        double mag=solar+rise;
        int hm=0;
        try{hm=HijrahDate.from(date.plusDays(1)).get(ChronoField.MONTH_OF_YEAR);}catch(DateTimeException ignored){}
        double isha=Double.isNaN(c.method.isha)?mag+(hm==9?120:90):solar+angle(lat,dec,-c.method.isha);
        EnumMap<Prayer,Double> raw=new EnumMap<>(Prayer.class);
        raw.put(Prayer.FAJR,solar-angle(lat,dec,-c.method.fajr));raw.put(Prayer.SUNRISE,solar-rise);
        raw.put(Prayer.DHUHR,solar);raw.put(Prayer.ASR,solar+asr);raw.put(Prayer.MAGHRIB,mag);raw.put(Prayer.ISHA,isha);
        EnumMap<Prayer,Event> all=new EnumMap<>(Prayer.class);
        for(Map.Entry<Prayer,Double> e:raw.entrySet()){
            Prayer p=e.getKey();all.put(p,new Event(p,at(date,e.getValue()+c.offsets.getOrDefault(p,0),c.place.zone),null));
        }
        ZonedDateTime sunrise=all.get(Prayer.SUNRISE).start,dhuhr=all.get(Prayer.DHUHR).start;
        Event ish=new Event(Prayer.ISHRAQ,null,null),cha=new Event(Prayer.CHASHT,null,null);
        if(sunrise!=null&&dhuhr!=null&&sunrise.toLocalDate().equals(date)&&dhuhr.toLocalDate().equals(date)){
            ZonedDateTime start=sunrise.plusMinutes(20), finish=dhuhr.minusMinutes(c.buffer), cut=date.atTime(cutoffHour(date,c),0).atZone(c.place.zone);
            if(start.isBefore(finish)){
                ZonedDateTime ishEnd=cut.isBefore(finish)?cut:finish;
                if(start.isBefore(ishEnd))ish=new Event(Prayer.ISHRAQ,start,ishEnd);
                ZonedDateTime chaStart=cut.isAfter(start)?cut:start;
                if(chaStart.isBefore(finish))cha=new Event(Prayer.CHASHT,chaStart,finish);
            }
        }
        all.put(Prayer.ISHRAQ,ish);all.put(Prayer.CHASHT,cha);
        List<Event> ordered=new ArrayList<>();for(Prayer p:Prayer.values())ordered.add(all.get(p));return ordered;
    }
    public static Event next(Instant now,Config c){
        LocalDate d=now.atZone(c.place.zone).toLocalDate();Event best=null;
        for(int i=-1;i<=3;i++) for(Event e:schedule(d.plusDays(i),c)) if(e.prayer.farz&&e.available()&&e.start.toInstant().isAfter(now)&&(best==null||e.start.isBefore(best.start)))best=e;
        return best;
    }
    public static String time(ZonedDateTime t){return t==null?"—":t.format(DateTimeFormatter.ofPattern("h:mm a",Locale.ENGLISH));}
    public static String window(Event e){return time(e.start)+(e.end==null?"":" – "+time(e.end));}
    public static String hijri(LocalDate day){
        try{return HijrahDate.from(day).format(DateTimeFormatter.ofPattern("d MMMM yyyy",Locale.ENGLISH))+" AH";}catch(Exception ignored){return "Hijri date unavailable";}
    }
    public static String remaining(Instant now,Instant target){
        long s=Math.max(0,Duration.between(now,target).getSeconds());
        return String.format(Locale.US,"%02d:%02d:%02d",s/3600,(s/60)%60,s%60);
    }
    public static double qibla(Place p) {
        double phi=rad(p.lat), kaaba=rad(21.4225), delta=rad(39.8262-p.lon);
        return (deg(Math.atan2(Math.sin(delta),Math.cos(phi)*Math.tan(kaaba)-Math.sin(phi)*Math.cos(delta)))+360)%360;
    }
    public static ZonedDateTime[] lastThird(LocalDate d,Config c){
        ZonedDateTime sunset=get(schedule(d.minusDays(1),c),Prayer.MAGHRIB).start;
        ZonedDateTime fajr=get(schedule(d,c),Prayer.FAJR).start;
        if(sunset==null||fajr==null||!sunset.isBefore(fajr))return null;
        return new ZonedDateTime[]{fajr.minusSeconds(Duration.between(sunset,fajr).getSeconds()/3),fajr};
    }
    public static Event get(List<Event> day,Prayer p){return day.get(p.ordinal());}
}
