/**
 * Asks the audio service to read a policy again, the way ColorOS announces one from the cloud:
 * rom_update=true for Multimedia_Daemon_List.xml, meta_policy_update=true for Meta_Audio_Policy.xml.
 * common/policy.sh runs it with app_process after the choice about stereo songs has changed.
 *
 *     javac -source 11 -target 11 -d out tools/Reload.java
 *     java -cp <build-tools>/lib/d8.jar com.android.tools.r8.D8 --release --min-api 35 --output out out/Reload.class
 *     cp out/classes.dex common/reload.dex
 */
public class Reload {
    public static void main(String[] args) throws Exception {
        java.lang.reflect.Method set = Class.forName("android.media.AudioSystem").getMethod("setParameters", String.class);
        for (String parameter : args) if ((Integer) set.invoke(null, parameter) != 0) System.exit(1);
        System.exit(0);
    }
}
