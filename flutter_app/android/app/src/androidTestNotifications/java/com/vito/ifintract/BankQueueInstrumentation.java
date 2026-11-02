package com.vito.ifintract;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.ContextWrapper;
import android.os.Bundle;
import java.io.File;
import java.io.FileInputStream;
import java.io.DataInputStream;
import java.io.StringWriter;
import java.io.PrintWriter;
import java.util.HashMap;
import java.util.Map;

/** Uses an isolated fixture directory; Java avoids stripped Kotlin test-only helpers. */
public class BankQueueInstrumentation extends Instrumentation {
    @Override public void onCreate(Bundle args) { super.onCreate(args); start(); }
    private void verify(boolean condition, String message) {
        if (!condition) throw new IllegalStateException(message);
    }
    private Map<String, Object> patch(String key, Object value) {
        Map<String, Object> result = new HashMap<>(); result.put(key, value); return result;
    }
    @Override public void onStart() {
        Bundle result = new Bundle();
        try {
            final File directory = new File(getTargetContext().getCacheDir(), "bank-queue-test-" + System.nanoTime());
            directory.mkdirs();
            ContextWrapper fixture = new ContextWrapper(getTargetContext()) {
                @Override public File getNoBackupFilesDir() { return directory; }
            };
            String owner = "fixture-bank-owner";
            BankNotificationStore store = new BankNotificationStore(fixture);
            store.setEnabled(true, owner);
            long now = System.currentTimeMillis() + 1000;
            BankNotificationParser.Parsed parsed = BankNotificationParser.INSTANCE.parse(
                "com.bca.mybca.omni.android", "Financial Diary", "You spent IDR 45,000.00 at Groceries.", now);
            verify(parsed != null, "parse fixture");
            BankNotificationStore.Capture capture = store.capture("com.bca.mybca.omni.android", "fixture-source", now, now, parsed);
            verify(capture.isNew() && capture.getId() != null, "capture must persist");
            File journal = new File(directory, "bank-notification-queue.v1.enc");
            byte[] disk = new byte[(int)journal.length()];
            DataInputStream input = new DataInputStream(new FileInputStream(journal));
            try { input.readFully(disk); } finally { input.close(); }
            verify(disk.length > 30 && disk[0] == 1, "encrypted envelope");
            verify(new String(disk, java.nio.charset.StandardCharsets.ISO_8859_1).indexOf("Groceries") < 0, "plaintext must not appear");
            BankNotificationStore restored = new BankNotificationStore(fixture);
            verify(restored.list(owner).size() == 1, "restart recovery");
            verify(restored.list("other-user").isEmpty(), "owner isolation");
            verify(!restored.capture("com.bca.mybca.omni.android", "fixture-source", now, now+10, parsed).isNew(), "duplicate update");
            verify(restored.list(owner).size() == 1, "one draft after duplicate");
            restored.update(owner, capture.getId(), patch("status", "saving"));
            verify("saving".equals(new BankNotificationStore(fixture).list(owner).get(0).get("status")), "durable sending");
            restored.update(owner, capture.getId(), patch("status", "uncertain"));
            restored.syncOwner("");
            verify(!Boolean.TRUE.equals(restored.stateSummary("").get("enabled")), "logout disables capture");
            restored.syncOwner(owner);
            verify(Boolean.TRUE.equals(restored.stateSummary(owner).get("enabled")), "owner opt-in recovery");
            verify("uncertain".equals(restored.list(owner).get(0).get("status")), "uncertain retained");
            result.putString("protection", String.valueOf(restored.stateSummary(owner).get("protection")));
            restored.setEnabled(false, owner);
            verify(restored.capture("com.bca.mybca.omni.android", "new-source", now+20, now+20, parsed).getId() == null, "disabled capture");
            File[] files = directory.listFiles();
            if (files != null) for (File file : files) file.delete();
            directory.delete();
            result.putInt("checksPassed", 7);
            result.putString("stream", "Bank queue device checks passed: encryption, restart, duplicate, owner, durable sending, opt-in, disable.\n");
            finish(Activity.RESULT_OK, result);
        } catch (Exception error) {
            StringWriter diagnostic = new StringWriter(); error.printStackTrace(new PrintWriter(diagnostic));
            result.putString("diagnostic", diagnostic.toString());
            result.putString("stream", "Bank queue checks failed: " + error.getClass().getSimpleName() + "\n");
            finish(Activity.RESULT_CANCELED, result);
        }
    }
}
