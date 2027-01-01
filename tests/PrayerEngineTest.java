import com.aaquibumar.rukniisalah.android.PrayerEngine;
import static com.aaquibumar.rukniisalah.android.PrayerEngine.*;
import java.time.*;
import java.util.*;
public class PrayerEngineTest {
    static void require(boolean ok, String message){if(!ok)throw new AssertionError(message);}
    public static void main(String[] args){
        Place city=CITIES[0];Config winter=new Config(city,Method.KARACHI,true,0,5,Map.of());
        LocalDate jan=LocalDate.of(2027,1,1),jul=LocalDate.of(2027,7,1);
        for(LocalDate d:List.of(jan,jul)){
            List<Event> schedule=PrayerEngine.schedule(d,winter);
            require(schedule.size()==8,"Eight daily events");
            ZonedDateTime last=null;
            for(Event e:schedule){require(e.available(),e.prayer+" available");if(last!=null)require(last.isBefore(e.start),"Prayer order");last=e.start;require(e.start.getZone().equals(city.zone),"Location timezone");}
            Event rise=get(schedule,Prayer.SUNRISE), ish=get(schedule,Prayer.ISHRAQ), chasht=get(schedule,Prayer.CHASHT);
            require(ish.start.equals(rise.start.plusMinutes(20)),"Ishraq +20");
            require(ish.end.equals(chasht.start),"Continuous voluntary windows");
            require(ish.end.getHour()==(d.equals(jan)?10:9),"Seasonal cutoff");
            require(chasht.end.equals(get(schedule,Prayer.DHUHR).start.minusMinutes(5)),"Chasht buffer");
            require(next(last.toInstant(),winter).prayer==Prayer.FAJR,"Next day Fajr");
            ZonedDateTime[] night=lastThird(d,winter);require(night!=null&&night[0].isBefore(night[1]),"Tahajjud");
        }
        require(qibla(city)>270&&qibla(city)<290,"Qibla toward Makkah");
        Config standard=new Config(city,Method.KARACHI,false,0,5,Map.of());
        require(get(schedule(jan,winter),Prayer.ASR).start.isAfter(get(schedule(jan,standard),Prayer.ASR).start),"Hanafi Asr later");
        Config adjusted=new Config(city,Method.KARACHI,true,0,5,Map.of(Prayer.FAJR,3));
        require(get(schedule(jan,adjusted),Prayer.FAJR).start.equals(get(schedule(jan,winter),Prayer.FAJR).start.plusMinutes(3)),"Minute adjustment");
        require(hijri(jan).endsWith("AH"),"Hijri date");
        require(remaining(Instant.EPOCH,Instant.EPOCH.plusSeconds(3661)).equals("01:01:01"),"Countdown");
        Config polar=new Config(new Place("Polar",89,0,"UTC"),Method.KARACHI,true,0,5,Map.of());
        require(!get(schedule(jul,polar),Prayer.SUNRISE).available(),"Unavailable high-latitude time");
        System.out.println("Prayer engine tests passed");for(Event e:schedule(jan,winter))System.out.println(e.prayer+" "+window(e));
    }
}
