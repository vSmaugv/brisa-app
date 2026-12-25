package org.onyxserver.brisa;

import android.app.AlertDialog;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.media.AudioAttributes;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.PowerManager;
import android.provider.Settings;
import android.webkit.WebSettings;

import com.getcapacitor.BridgeActivity;

/**
 * Brisa · app de Android.
 * Abre verano.onyxserver.org adentro de la app y prepara los avisos con la app cerrada:
 *  - Canal "Alertas urgentes": suena como alarma (aunque el celular esté en silencio) y vibra fuerte.
 *  - Canal "Avisos": llamados, momentos, guardia y pruebas, con sonido normal.
 *  - Pide una sola vez que Android no frene la app para ahorrar batería (si no, los avisos se demoran).
 */
public class MainActivity extends BridgeActivity {

    private static final long[] VIB_URG = {0, 600, 150, 600, 150, 1000, 150, 600, 150, 1000};

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        createChannels();
        try {
            WebSettings ws = getBridge().getWebView().getSettings();
            ws.setMediaPlaybackRequiresUserGesture(false); // la sirena tiene que poder sonar sola
        } catch (Exception ignored) { }
        askBatteryOnce();
    }

    private void createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;

        NotificationChannel urg = new NotificationChannel("urgente", "Alertas urgentes", NotificationManager.IMPORTANCE_HIGH);
        urg.setDescription("Pedidos de ayuda urgentes, protocolo de emergencia y llamados de coordinación. Suenan como alarma.");
        AudioAttributes alarm = new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build();
        urg.setSound(Uri.parse("android.resource://" + getPackageName() + "/" + R.raw.emergencia), alarm);
        urg.enableVibration(true);
        urg.setVibrationPattern(VIB_URG);
        urg.enableLights(true);
        urg.setLightColor(0xFFDC2626);
        urg.setBypassDnd(true);
        urg.setLockscreenVisibility(android.app.Notification.VISIBILITY_PUBLIC);
        nm.createNotificationChannel(urg);

        NotificationChannel av = new NotificationChannel("avisos", "Avisos", NotificationManager.IMPORTANCE_HIGH);
        av.setDescription("Momentos, horario de guardia, pedidos de ayuda normales y avisos de prueba.");
        av.enableVibration(true);
        av.setVibrationPattern(new long[]{0, 250, 120, 250});
        av.setLockscreenVisibility(android.app.Notification.VISIBILITY_PUBLIC);
        nm.createNotificationChannel(av);
    }

    private void askBatteryOnce() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return;
        PowerManager pm = (PowerManager) getSystemService(Context.POWER_SERVICE);
        if (pm == null || pm.isIgnoringBatteryOptimizations(getPackageName())) return;
        SharedPreferences sp = getSharedPreferences("brisa", MODE_PRIVATE);
        if (sp.getBoolean("bateria_preguntada", false)) return;
        sp.edit().putBoolean("bateria_preguntada", true).apply();
        new AlertDialog.Builder(this)
                .setTitle("Que los avisos no se demoren")
                .setMessage("Para que las alertas de Brisa te lleguen al instante aunque la app esté cerrada, " +
                        "dejá que funcione sin el ahorro de batería. En la próxima pantalla tocá «Permitir».")
                .setPositiveButton("Continuar", (d, w) -> openBatterySettings())
                .setNegativeButton("Ahora no", null)
                .show();
    }

    /** También se puede llamar desde la guía de avisos de la app. */
    public void openBatterySettings() {
        try {
            Intent i = new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName()));
            startActivity(i);
        } catch (Exception e) {
            try { startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); } catch (Exception ignored) { }
        }
    }
}
