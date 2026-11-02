package com.akunkeuangan.mobile;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Fully native Android UI and REST client; no WebView/Flutter/WebView bridge. */
public final class MainActivity extends Activity {
    private static final String PREFS = "akun-keuangan-native";
    private static final int PICK_FILE = 5101;
    private static final int PICK_DATE = 5102;
    private static final String[] NAV = {
            "Dashboard", "Report", "Akun Keuangan", "Kategori", "Transaksi", "Integrasi",
            "Daily Schedule", "Audit Trail", "Upload File", "Tanya AI", "Manajemen User",
            "Dokumentasi API", "Pengaturan", "Log Request"
    };

    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());
    private android.content.SharedPreferences prefs;
    private LinearLayout root;
    private LinearLayout content;
    private TextView message;
    private ApiClient api;
    private String apiHost;
    private String dailyHost;
    private String identity;
    private String token;
    private boolean loginV2;
    private String page = "Dashboard";
    private long selectedAccountId;
    private JSONObject selectedAccount;
    private JSONArray cachedAccounts = new JSONArray();
    private int dailyMax = 1000;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setStatusBarColor(Color.rgb(15, 19, 30));
        getWindow().setNavigationBarColor(Color.rgb(15, 19, 30));
        prefs = getSharedPreferences(PREFS, MODE_PRIVATE);
        apiHost = prefs.getString("apiHost", ApiClient.DEFAULT_API);
        dailyHost = prefs.getString("dailyHost", ApiClient.DEFAULT_DAILY);
        identity = prefs.getString("identity", "");
        token = SecretStore.getToken(this);
        loginV2 = prefs.getBoolean("loginV2", false);
        selectedAccountId = prefs.getLong("selectedAccount", 0);
        if (token.isEmpty()) showLogin();
        else { makeApi(); showHome(); }
    }

    private void makeApi() {
        api = new ApiClient(apiHost, dailyHost, token, identity, loginV2, prefs == null ? "" : prefs.getString("aiServer", ""));
    }

    private int dp(float x) { return Math.round(x * getResources().getDisplayMetrics().density); }
    private LinearLayout vertical() { LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.VERTICAL); return l; }
    private LinearLayout horizontal() { LinearLayout l = new LinearLayout(this); l.setOrientation(LinearLayout.HORIZONTAL); l.setGravity(Gravity.CENTER_VERTICAL); return l; }
    private LinearLayout.LayoutParams params(int w, int h) { return new LinearLayout.LayoutParams(w, h); }
    private TextView text(String value, float size, int color, boolean bold) {
        TextView t = new TextView(this); t.setText(value == null ? "" : value); t.setTextSize(size); t.setTextColor(color);
        if (bold) t.setTypeface(null, android.graphics.Typeface.BOLD); return t;
    }
    private TextView title(String value) { TextView t = text(value, 25, Color.WHITE, true); LinearLayout.LayoutParams p = params(-1, -2); p.setMargins(0, dp(18), 0, dp(12)); content.addView(t, p); return t; }
    private Button button(String label, Runnable action) {
        Button b = new Button(this); b.setText(label); b.setAllCaps(false); b.setOnClickListener(v -> action.run()); return b;
    }
    private EditText edit(String hint, String value, int inputType) {
        EditText e = new EditText(this); e.setSingleLine(true); e.setTextSize(16); e.setHint(hint); e.setInputType(inputType);
        if (value != null) e.setText(value); e.setPadding(dp(12), dp(8), dp(12), dp(8)); return e;
    }
    private Spinner spinner(String[] values, int selected) {
        Spinner s = new Spinner(this); ArrayAdapter<String> a = new ArrayAdapter<>(this, android.R.layout.simple_spinner_item, values);
        a.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item); s.setAdapter(a);
        if (selected >= 0 && selected < values.length) s.setSelection(selected); return s;
    }
    private void field(LinearLayout parent, String label, View control) {
        TextView caption = text(label, 13, Color.rgb(167, 180, 202), true);
        LinearLayout.LayoutParams cp = params(-1, -2); cp.topMargin = dp(12); parent.addView(caption, cp);
        LinearLayout.LayoutParams vp = params(-1, -2); vp.topMargin = dp(4); parent.addView(control, vp);
    }

    private void shell(String heading, boolean loggedIn) {
        root = vertical(); root.setBackgroundColor(Color.rgb(15, 19, 30));
        if (loggedIn) {
            LinearLayout bar = horizontal(); bar.setBackgroundColor(Color.rgb(24, 31, 46)); bar.setPadding(dp(8), 0, dp(8), 0);
            Button menu = button("☰", this::showNavigation); bar.addView(menu, params(dp(50), dp(54)));
            TextView appName = text("Akun Keuangan", 16, Color.WHITE, true); bar.addView(appName, new LinearLayout.LayoutParams(0, -2, 1));
            Button refresh = button("↻", () -> loadPage(page)); bar.addView(refresh, params(dp(48), dp(54)));
            Button more = button("⋮", this::showQuickActions); bar.addView(more, params(dp(48), dp(54)));
            root.addView(bar, params(-1, dp(56)));
        }
        ScrollView scroll = new ScrollView(this); scroll.setFillViewport(true);
        content = vertical(); content.setPadding(dp(16), dp(8), dp(16), dp(24)); scroll.addView(content);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
        message = text("", 13, Color.rgb(186, 198, 218), false); message.setPadding(dp(16), dp(4), dp(16), dp(8));
        root.addView(message, params(-1, -2));
        setContentView(root);
        applyTheme();
    }

    private void showLogin() {
        shell("Login", false);
        content.setGravity(Gravity.CENTER_VERTICAL);
        TextView logo = text("AK", 30, Color.WHITE, true); logo.setGravity(Gravity.CENTER); logo.setBackgroundColor(Color.rgb(79, 124, 255));
        LinearLayout.LayoutParams lp = params(dp(72), dp(72)); lp.bottomMargin = dp(18); content.addView(logo, lp);
        content.addView(text("Akun Keuangan", 28, Color.WHITE, true));
        TextView intro = text("Masuk ke backend akunkeuangan-service-v2", 15, Color.rgb(169, 181, 201), false); LinearLayout.LayoutParams ip = params(-1, -2); ip.topMargin = dp(5); content.addView(intro, ip);
        EditText host = edit("192.168.100.210:9090", apiHost, android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        field(content, "Host API akun", host);
        EditText email = edit("email@contoh.com", identity, android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        field(content, "Email login", email);
        EditText password = edit("Password", "", android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        field(content, "Password", password);
        Spinner version = spinner(new String[]{"v1 — /api/v1/user/login", "v2 — /api/v1/user/loginv2"}, loginV2 ? 1 : 0);
        field(content, "Versi endpoint login", version);
        LinearLayout actions = horizontal();
        Button ping = button("Test", () -> runIo("Menguji koneksi…", () -> {
            ApiClient client = new ApiClient(host.getText().toString(), dailyHost, "", email.getText().toString(), version.getSelectedItemPosition() == 1, "");
            ApiClient.Response result = client.ping(host.getText().toString(), version.getSelectedItemPosition() == 1);
            return "Host merespons HTTP " + result.status;
        }, result -> toast(result)));
        actions.addView(ping, new LinearLayout.LayoutParams(0, dp(54), 1));
        Button login = button("Masuk", () -> {
            String enteredEmail = email.getText().toString().trim(); String enteredPassword = password.getText().toString();
            if (enteredEmail.isEmpty() || enteredPassword.isEmpty()) { toast("Email dan password wajib diisi."); return; }
            String selectedHost = ApiClient.trimHost(host.getText().toString(), ApiClient.DEFAULT_API);
            boolean selectedV2 = version.getSelectedItemPosition() == 1;
            runIo("Sedang masuk…", () -> {
                ApiClient client = new ApiClient(selectedHost, dailyHost, "", enteredEmail, selectedV2, "");
                JSONObject result = client.login(selectedHost, enteredEmail, enteredPassword, selectedV2);
                String newToken = result.optString("token", ""); if (newToken.isEmpty()) throw new IOException("Login tidak mengembalikan token.");
                return new String[]{selectedHost, enteredEmail, newToken, String.valueOf(selectedV2)};
            }, result -> {
                String[] values = (String[]) result; apiHost = values[0]; identity = values[1]; token = values[2]; loginV2 = Boolean.parseBoolean(values[3]);
                prefs.edit().putString("apiHost", apiHost).putString("identity", identity)
                        .putBoolean("loginV2", loginV2).apply();
                try { SecretStore.saveToken(this, token); }
                catch (Exception e) { token = ""; toast("Gagal mengamankan token login di Android Keystore."); showLogin(); return; }
                makeApi(); showHome();
            });
        });
        actions.addView(login, new LinearLayout.LayoutParams(0, dp(54), 2));
        LinearLayout.LayoutParams ap = params(-1, dp(58)); ap.topMargin = dp(18); content.addView(actions, ap);
        TextView note = text("API langsung dari aplikasi native. Jangan gunakan jaringan publik tanpa VPN/HTTPS.", 13, Color.rgb(147, 161, 184), false);
        LinearLayout.LayoutParams np = params(-1, -2); np.topMargin = dp(16); content.addView(note, np);
    }

    private void showHome() {
        shell(page, true);
        TextView greeting = text("Login: " + identity, 12, Color.rgb(147, 161, 184), false); content.addView(greeting);
        loadPage(page);
    }

    private void showNavigation() {
        new AlertDialog.Builder(this).setTitle("Menu")
                .setItems(NAV, (dialog, which) -> { page = NAV[which]; loadPage(page); }).show();
    }

    private void showQuickActions() {
        String[] options = {"Ganti akun aktif", "Pengaturan", "Log request", "Keluar"};
        new AlertDialog.Builder(this).setTitle("Akun Keuangan").setItems(options, (dialog, which) -> {
            if (which == 0) chooseAccount(); else if (which == 1) { page = "Pengaturan"; loadPage(page); }
            else if (which == 2) { page = "Log Request"; loadPage(page); } else logout();
        }).show();
    }

    private void loadPage(String target) {
        page = target; if (content == null || api == null) return; content.removeAllViews();
        title(target);
        switch (target) {
            case "Dashboard": loadDashboard(); break;
            case "Report": loadReport(); break;
            case "Akun Keuangan": loadAccounts(); break;
            case "Kategori": loadCategories(); break;
            case "Transaksi": loadTransactions(); break;
            case "Integrasi": renderIntegration(); break;
            case "Daily Schedule": renderDailySchedule(); break;
            case "Tanya AI": renderAi(); break;
            case "Audit Trail": renderAudit(); break;
            case "Upload File": renderUpload(); break;
            case "Manajemen User": loadUsers(); break;
            case "Dokumentasi API": renderApiDocs(); break;
            case "Pengaturan": renderSettings(); break;
            case "Log Request": renderLogs(); break;
            default: content.addView(text("Fitur tidak tersedia.", 15, Color.WHITE, false));
        }
    }

    private void async(String loading, IoTask task, UiTask success) {
        showMessage(loading);
        io.execute(() -> {
            try { Object value = task.run(); main.post(() -> { showMessage(""); success.run(value); }); }
            catch (Exception e) { main.post(() -> { showMessage(""); showError(e); }); }
        });
    }
    private void runIo(String loading, IoTask task, UiTask success) { async(loading, task, success); }
    private void showMessage(String value) { if (message != null) message.setText(value); }
    private void showError(Exception e) { new AlertDialog.Builder(this).setTitle("Request gagal").setMessage(e.getMessage() == null ? e.toString() : e.getMessage()).setPositiveButton("Tutup", null).show(); }
    private void toast(String value) { Toast.makeText(this, value, Toast.LENGTH_LONG).show(); }

    private void loadAccounts() {
        async("Memuat akun…", () -> api.accounts(), value -> {
            cachedAccounts = (JSONArray) value;
            if (cachedAccounts.length() == 0) { card("Belum ada akun", "Buat akun keuangan untuk mulai.", null); buttonRow("+ Buat akun", () -> accountForm(null)); return; }
            buttonRow("+ Buat akun", () -> accountForm(null));
            for (int i = 0; i < cachedAccounts.length(); i++) {
                JSONObject row = cachedAccounts.optJSONObject(i); if (row == null) continue;
                long id = row.optLong("id"); String accountName = row.optString("name", "(tanpa nama)");
                String subtitle = row.optString("accountNumber", "#" + id) + "\nSaldo: " + ApiClient.money(row.optDouble("saldo")) + (id == selectedAccountId ? "\nAKUN AKTIF" : "");
                card(accountName, subtitle, () -> accountActions(row));
            }
        });
    }

    private void accountActions(JSONObject row) {
        String[] items = {"Pakai sebagai akun aktif", "Detail", "Edit"};
        new AlertDialog.Builder(this).setTitle(row.optString("name", "Akun")).setItems(items, (d, which) -> {
            if (which == 0) { selectAccount(row); loadPage("Dashboard"); }
            else if (which == 1) detailDialog("Detail akun", row);
            else async("Memuat data terbaru…", () -> api.account(row.optLong("id")), value -> accountForm((JSONObject) value));
        }).show();
    }
    private void accountForm(JSONObject current) {
        boolean editing = current != null; LinearLayout form = vertical(); form.setPadding(dp(8), dp(4), dp(8), dp(4));
        EditText name = edit("Nama akun", editing ? current.optString("name", "") : "", 1); field(form, "Nama akun", name);
        EditText description = edit("Deskripsi (opsional)", editing ? current.optString("description", "") : "", 1); field(form, "Deskripsi", description);
        EditText type = edit("Account type (wajib saat buat)", editing ? String.valueOf(current.optInt("accountType", 1)) : "1", android.text.InputType.TYPE_CLASS_NUMBER); field(form, "Account type", type);
        Spinner activation = spinner(new String[]{"1 — Active", "5 — InActive", "4 — Suspended", "2 — Deactivated"}, 0); field(form, "Activation type", activation);
        new AlertDialog.Builder(this).setTitle(editing ? "Edit akun" : "Buat akun").setView(form).setNegativeButton("Batal", null).setPositiveButton(editing ? "Simpan" : "Buat", (d, w) -> {
            String n = name.getText().toString(), desc = description.getText().toString(); int act = activationValue(activation.getSelectedItemPosition());
            async("Menyimpan akun… (bisa sampai 2 menit)", () -> editing ? api.updateAccount(current, n, desc, act) : api.createAccount(n, desc, Long.parseLong(type.getText().toString()), act), result -> { toast(editing ? "Akun diperbarui." : "Akun dibuat."); loadPage("Akun Keuangan"); });
        }).show();
    }

    private void loadCategories() {
        if (!ensureAccount()) return;
        async("Memuat kategori…", () -> api.categories(selectedAccountId), value -> {
            JSONArray list = (JSONArray) value; buttonRow("+ Tambah kategori", () -> categoryForm(null));
            for (int i = 0; i < list.length(); i++) { JSONObject row = list.optJSONObject(i); if (row == null) continue;
                card(row.optString("category_name", "-"), "ID #" + row.optLong("id") + " · " + (row.optInt("category_type") == 1 ? "Pemasukan / CREDIT" : "Pengeluaran / DEBIT"), () -> categoryActions(row)); }
        });
    }
    private void categoryActions(JSONObject row) {
        new AlertDialog.Builder(this).setTitle(row.optString("category_name", "Kategori")).setItems(new String[]{"Detail", "Edit"}, (d, which) -> {
            if (which == 1) async("Memuat kategori…", () -> api.category(selectedAccountId, row.optLong("id")), v -> categoryForm((JSONObject) v));
            else detailDialog("Detail kategori", row);
        }).show();
    }
    private void categoryForm(JSONObject current) {
        boolean editing = current != null; LinearLayout f = vertical(); EditText name = edit("Nama kategori", editing ? current.optString("category_name", "") : "", 1); field(f, "Nama kategori", name);
        Spinner type = spinner(new String[]{"1 — Pemasukan (CREDIT)", "2 — Pengeluaran (DEBIT)"}, editing && current.optInt("category_type") == 2 ? 1 : 0); field(f, "Arah", type);
        new AlertDialog.Builder(this).setTitle(editing ? "Edit kategori" : "Buat kategori").setView(f).setNegativeButton("Batal", null).setPositiveButton("Simpan", (d, w) -> async("Menyimpan kategori…", () -> api.saveCategory(selectedAccountId, editing ? current.optLong("id") : 0, name.getText().toString(), type.getSelectedItemPosition() + 1), value -> loadPage("Kategori"))).show();
    }

    private void loadTransactions() {
        if (!ensureAccount()) return;
        async("Memuat transaksi…", () -> api.transactions(selectedAccountId), value -> {
            JSONArray list = (JSONArray) value; buttonRow("+ Catat transaksi", () -> transactionForm(null));
            double income = 0, expense = 0;
            for (int i = 0; i < list.length(); i++) { JSONObject r = list.optJSONObject(i); if (r == null) continue;
                double amount = r.optDouble("nominal"); if (r.optInt("jenis") == 1) income += amount; else expense += amount; }
            card("Ringkasan transaksi", "Masuk " + ApiClient.money(income) + "\nKeluar " + ApiClient.money(expense) + "\nSelisih " + ApiClient.money(income-expense), null);
            for (int i = 0; i < list.length(); i++) { JSONObject row = list.optJSONObject(i); if (row != null) card(row.optString("name", "-"), row.optString("transactionDate", "-") + " · " + (row.optInt("jenis") == 1 ? "Pemasukan" : "Pengeluaran") + " · " + ApiClient.money(row.optDouble("nominal")), () -> transactionActions(row)); }
        });
    }
    private void transactionActions(JSONObject row) {
        new AlertDialog.Builder(this).setTitle(row.optString("name", "Transaksi")).setItems(new String[]{"Detail", "Edit"}, (d, which) -> {
            if (which == 0) detailDialog("Detail transaksi", row);
            else async("Memuat detail…", () -> api.transaction(selectedAccountId, row.optLong("id")), v -> transactionForm((JSONObject) v));
        }).show();
    }
    private void transactionForm(JSONObject current) {
        boolean editing = current != null; LinearLayout f = vertical();
        EditText name = edit("Nama transaksi", editing ? current.optString("name", "") : "", 1); field(f, "Nama", name);
        EditText desc = edit("Deskripsi (opsional)", editing ? current.optString("description", "") : "", 1); field(f, "Deskripsi", desc);
        Spinner direction = spinner(new String[]{"1 — Pemasukan", "2 — Pengeluaran"}, editing && current.optInt("jenis") == 2 ? 1 : 0); field(f, "Jenis", direction);
        EditText amount = edit("Nominal", editing ? String.valueOf(current.optDouble("nominal")) : "", android.text.InputType.TYPE_CLASS_NUMBER | android.text.InputType.TYPE_NUMBER_FLAG_DECIMAL); field(f, "Nominal", amount);
        EditText date = edit("yyyy-MM-ddTHH:mm:ss", editing ? current.optString("transactionDate", "") : new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.US).format(new Date()), 1); field(f, "Tanggal transaksi (ISO local)", date);
        EditText cat = edit("ID kategori (opsional)", editing && current.optJSONObject("category") != null ? String.valueOf(current.optJSONObject("category").optLong("id")) : "", android.text.InputType.TYPE_CLASS_NUMBER); field(f, "ID kategori", cat);
        EditText external = edit("External reference (opsional)", editing ? current.optString("externalreference", "") : "", 1); if (!editing) field(f, "External reference", external);
        new AlertDialog.Builder(this).setTitle(editing ? "Edit transaksi" : "Catat transaksi").setView(f).setNegativeButton("Batal", null).setPositiveButton("Simpan", (d, w) -> {
            try { long categoryId = cat.getText().toString().trim().isEmpty() ? 0 : Long.parseLong(cat.getText().toString()); double nominal = Double.parseDouble(amount.getText().toString());
                async("Menyimpan transaksi…", () -> api.saveTransaction(selectedAccountId, editing ? current.optLong("id") : 0, name.getText().toString(), desc.getText().toString(), direction.getSelectedItemPosition()+1, nominal, date.getText().toString(), categoryId, external.getText().toString()), v -> loadPage("Transaksi"));
            } catch (Exception e) { toast("Nominal/ID kategori tidak valid."); }
        }).show();
    }

    private boolean ensureAccount() {
        if (selectedAccountId > 0 && selectedAccount != null) return true;
        if (selectedAccountId > 0) {
            async("Memuat akun aktif…", () -> api.account(selectedAccountId), value -> {
                JSONObject account = (JSONObject) value;
                if (account.has("id")) { selectedAccount = account; loadPage(page); }
                else { selectedAccountId = 0; prefs.edit().remove("selectedAccount").apply(); toast("Akun aktif sebelumnya tidak ditemukan; pilih akun lain."); loadAccountsForPicker(); }
            });
        } else {
            toast("Pilih akun aktif terlebih dahulu."); loadAccountsForPicker();
        }
        return false;
    }
    private void loadAccountsForPicker() { async("Memuat daftar akun…", () -> api.accounts(), v -> { cachedAccounts = (JSONArray) v; chooseAccount(); }); }
    private void chooseAccount() {
        if (cachedAccounts.length() == 0) { loadAccounts(); return; }
        String[] names = new String[cachedAccounts.length()]; for (int i=0;i<cachedAccounts.length();i++) { JSONObject a=cachedAccounts.optJSONObject(i); names[i]=a==null?"-":a.optString("name","-")+" · "+a.optString("accountNumber", "#"+a.optLong("id")); }
        new AlertDialog.Builder(this).setTitle("Pilih akun aktif").setItems(names,(d,which)->selectAccount(cachedAccounts.optJSONObject(which))).show();
    }
    private void selectAccount(JSONObject account) {
        if (account == null) return; selectedAccount=account; selectedAccountId=account.optLong("id"); prefs.edit().putLong("selectedAccount",selectedAccountId).apply(); toast("Akun aktif: "+account.optString("name"));
    }

    private void loadDashboard() {
        if (!ensureAccount()) { buttonRow("Pilih akun", this::loadAccountsForPicker); return; }
        async("Memuat dashboard…", () -> new JSONArray[]{api.transactions(selectedAccountId), api.categories(selectedAccountId)}, value -> {
            JSONArray[] lists=(JSONArray[])value; JSONArray transactions=lists[0]; double income=0,expense=0;
            for(int i=0;i<transactions.length();i++){JSONObject t=transactions.optJSONObject(i);if(t==null)continue;if(t.optInt("jenis")==1)income+=t.optDouble("nominal");else expense+=t.optDouble("nominal");}
            card(selectedAccount.optString("name", "Rekening"), selectedAccount.optString("accountNumber", "#"+selectedAccountId)+"\nSaldo " + ApiClient.money(selectedAccount.optDouble("saldo")), this::chooseAccount);
            card("Pemasukan",ApiClient.money(income),null); card("Pengeluaran",ApiClient.money(expense),null); card("Selisih",ApiClient.money(income-expense),null);
            card("Kategori",lists[1].length()+" kategori · "+transactions.length()+" transaksi",()->loadPage("Report"));
            for(int i=0;i<Math.min(10,transactions.length());i++){JSONObject t=transactions.optJSONObject(i);if(t!=null)card(t.optString("name","-"),t.optString("transactionDate","")+" · "+ApiClient.money(t.optDouble("nominal")),()->detailDialog("Transaksi terbaru",t));}
            buttonRow("Ganti akun aktif",this::loadAccountsForPicker);
        });
    }
    private void loadReport() {
        if (!ensureAccount()) return;
        async("Menyusun report…", () -> new JSONArray[]{api.transactions(selectedAccountId), api.categories(selectedAccountId)}, value -> {
            JSONArray[] pair=(JSONArray[])value; JSONArray transactions=pair[0], categories=pair[1];
            EditText from=edit("Dari YYYY-MM-DD (kosong = semua)","",1),to=edit("Sampai YYYY-MM-DD (kosong = semua)","",1);
            field(content,"Filter tanggal",from);field(content,"Sampai tanggal",to);
            Spinner order=spinner(new String[]{"Terbaru dahulu","Terlama dahulu"},0);field(content,"Urutan",order);
            Runnable refresh=()->renderReportResults(transactions,categories,from.getText().toString(),to.getText().toString(),order.getSelectedItemPosition()==0);
            buttonRow("Terapkan filter",refresh);renderReportResults(transactions,categories,"","",true);
        });
    }
    private void renderReportResults(JSONArray transactions,JSONArray categories,String from,String to,boolean newest){
        double in=0,out=0; java.util.Map<Long,double[]> byCat=new java.util.LinkedHashMap<>(); java.util.Map<String,double[]> byMonth=new java.util.TreeMap<>();
        List<JSONObject> selected=new ArrayList<>();
        for(int i=0;i<transactions.length();i++){JSONObject t=transactions.optJSONObject(i);if(t==null)continue;String date=t.optString("transactionDate","");String day=date.length()>=10?date.substring(0,10):"";if(!from.isEmpty()&&!day.isEmpty()&&day.compareTo(from)<0)continue;if(!to.isEmpty()&&!day.isEmpty()&&day.compareTo(to)>0)continue;selected.add(t);double n=t.optDouble("nominal");int kind=t.optInt("jenis");if(kind==1)in+=n;else out+=n;JSONObject category=t.optJSONObject("category");long catId=category==null?0:category.optLong("id");double[] catValues=byCat.computeIfAbsent(catId,k->new double[3]);catValues[kind==1?0:1]+=n;catValues[2]++;String month=day.length()>=7?day.substring(0,7):"Tanpa tanggal";double[] monthValues=byMonth.computeIfAbsent(month,k->new double[3]);monthValues[kind==1?0:1]+=n;monthValues[2]++;}
        selected.sort((a,b)->{String da=a.optString("transactionDate","");String db=b.optString("transactionDate","");int cmp=da.compareTo(db);return newest?-cmp:cmp;});
        card("Ringkasan report", "Periode: "+(from.isEmpty()?"awal":"dari "+from)+" — "+(to.isEmpty()?"sekarang":to)+"\nPemasukan "+ApiClient.money(in)+"\nPengeluaran "+ApiClient.money(out)+"\nSelisih "+ApiClient.money(in-out),null);
        card("Jumlah data",selected.size()+" transaksi · "+categories.length()+" kategori",null);
        for(int i=0;i<categories.length();i++){JSONObject c=categories.optJSONObject(i);if(c==null)continue;double[] values=byCat.get(c.optLong("id"));if(values!=null)card("Kategori · "+c.optString("category_name","-"),"Pemasukan "+ApiClient.money(values[0])+" · Pengeluaran "+ApiClient.money(values[1])+" · "+(int)values[2]+" transaksi",null);}
        for(java.util.Map.Entry<String,double[]> entry:byMonth.entrySet()){double[] values=entry.getValue();card("Bulan · "+entry.getKey(),"Pemasukan "+ApiClient.money(values[0])+" · Pengeluaran "+ApiClient.money(values[1])+" · "+(int)values[2]+" transaksi",null);}
        card("Rincian transaksi",newest?"Urutan terbaru dahulu":"Urutan terlama dahulu",null);
        for(JSONObject t:selected){JSONObject category=t.optJSONObject("category");card(t.optString("name","-"),t.optString("transactionDate","-")+" · "+(t.optInt("jenis")==1?"Pemasukan":"Pengeluaran")+" · "+ApiClient.money(t.optDouble("nominal"))+" · "+(category==null?"Tanpa kategori":"Kategori #"+category.optLong("id")),()->detailDialog("Detail transaksi",t));}
    }

    private void renderIntegration() {
        card("GET /api/v1/integration", "Endpoint ini memproses ulang seluruh transaksi pending dan mengirim settlement instruction. Operasi dapat berdampak pada backend.", null);
        buttonRow("Jalankan replay…", () -> confirm("Replay settlement", "Kirim ulang transaksi yang belum diproses? Operasi ini mengubah state server.", true, () -> async("Replay berjalan…", () -> api.replayIntegration(), value -> detailDialog("Hasil replay", (JSONObject)value))));
    }

    private void renderDailySchedule() {
        EditText host=edit("Host Daily Schedule",dailyHost,android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);field(content,"Host service (terpisah dari host akun)",host);
        EditText day=edit("YYYY-MM-DD",new SimpleDateFormat("yyyy-MM-dd",Locale.US).format(new Date()),1);field(content,"Tanggal schedule",day);
        CheckBox[] checks=new CheckBox[6];String[] statuses={"AWAITING_TRIGGER","DONE","PENDING_DEPENDENCIES","FAILED","IN_PROGRESS","DELETED"};
        LinearLayout statusGroup=vertical();for(int i=0;i<statuses.length;i++){checks[i]=new CheckBox(this);checks[i].setText(statuses[i]);checks[i].setTextColor(Color.WHITE);checks[i].setChecked(i<5);statusGroup.addView(checks[i]);}field(content,"Status",statusGroup);
        Spinner service=spinner(new String[]{"Memuat business service… · 1"},0);field(content,"Satu business service (_business_service)",service);
        EditText max=edit("Maksimum item",String.valueOf(dailyMax),android.text.InputType.TYPE_CLASS_NUMBER);field(content,"Maksimum item",max);
        buttonRow("Ping service dan muat daftar filter",()->{dailyHost=ApiClient.trimHost(host.getText().toString(),ApiClient.DEFAULT_DAILY);prefs.edit().putString("dailyHost",dailyHost).apply();makeApi();async("Ping dan memuat filter Daily Schedule…",()->{ApiClient.Response ping=api.dailyPing();return new Object[]{ping,api.businessServices(),api.eventActions()};},result->{Object[] tuple=(Object[])result;JSONArray services=(JSONArray)tuple[1];List<String> labels=new ArrayList<>();for(int i=0;i<services.length();i++){JSONObject s=services.optJSONObject(i);if(s!=null){String id=s.optString("id","");labels.add(s.optString("displayName",s.optString("name","Business service"))+" · "+id);}}if(labels.isEmpty())labels.add("Core CSD service · 1");service.setAdapter(new ArrayAdapter<>(this,android.R.layout.simple_spinner_dropdown_item,labels));int preferred=0;for(int i=0;i<labels.size();i++)if(labels.get(i).endsWith(" · 1")){preferred=i;break;}service.setSelection(preferred);toast("Daily Schedule siap · "+services.length()+" business service · "+((JSONArray)tuple[2]).length()+" event action");});});
        buttonRow("Muat jadwal",()->{
            dailyHost=ApiClient.trimHost(host.getText().toString(),ApiClient.DEFAULT_DAILY);prefs.edit().putString("dailyHost",dailyHost).apply();makeApi();
            List<String> selected=new ArrayList<>();for(int i=0;i<checks.length;i++)if(checks[i].isChecked())selected.add(statuses[i]);
            String dayValue=day.getText().toString();String selectedService=(String)service.getSelectedItem();String serviceId=selectedService==null?"1":selectedService.replaceAll(".* · ","").trim();int limit;try{limit=Integer.parseInt(max.getText().toString());}catch(Exception e){limit=1000;}final int maxItems=limit;
            async("Memeriksa Daily Schedule…",()->{api.dailyPing();return api.scheduledEvents(dayValue,selected,serviceId,maxItems);},value->renderDailyRows((JSONArray)value,serviceId));
        });
        TextView hint=text("Semua request Daily Schedule memakai header user/roles/filter turunan user login. Trigger/Force run/Repeat hanya dikirim setelah konfirmasi.",13,Color.rgb(164,177,199),false);LinearLayout.LayoutParams hp=params(-1,-2);hp.topMargin=dp(12);content.addView(hint,hp);
    }
    private void renderDailyRows(JSONArray rows,String serviceId){
        List<JSONObject> filtered=new ArrayList<>();for(int i=0;i<rows.length();i++){JSONObject row=rows.optJSONObject(i);if(row==null)continue;String bs=row.optString("business_service","");if(!bs.isEmpty()&&!bs.equals(serviceId))continue;filtered.add(row);}
        card("Daily Schedule",filtered.size()+" event (service "+serviceId+")",null);
        for(JSONObject row:filtered){String name=row.optString("name","-");String status=row.optString("status","-");card(name,status+"\nSchedule: "+row.optString("scheduleddatetime",row.optString("scheduled_time","-"))+"\nDependency: "+(row.optString("hasdependencies","").equals("1")?"Ya":"Tidak"),()->dailyEventActions(row));}
    }
    private void dailyEventActions(JSONObject row){
        String status=row.optString("status","").toUpperCase(Locale.ROOT);List<String> options=new ArrayList<>();if("DONE".equals(status))options.add("Repeat");else if("AWAITING_TRIGGER".equals(status)){options.add("Trigger");options.add("Force run");}options.add("Detail");
        new AlertDialog.Builder(this).setTitle(row.optString("name","Daily event")).setItems(options.toArray(new String[0]),(d,which)->{
            String choice=options.get(which);if("Detail".equals(choice)){async("Memuat detail event…",()->api.scheduledEvent(row.optLong("id")),v->detailDialog("Scheduled event",(JSONObject)v));return;}
            async("Memuat event lengkap…",()->api.scheduledEvent(row.optLong("id")),value->{JSONObject event=(JSONObject)value;String operation="Repeat".equals(choice)?"REPEAT":"Force run".equals(choice)?"FORCED_TRIGGER":"TRIGGER";
                if("REPEAT".equals(operation)){EditText scheduled=edit("ISO date-time",new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'",Locale.US).format(new Date(System.currentTimeMillis()+300000)),1);new AlertDialog.Builder(this).setTitle("Repeat event").setMessage("Event akan dijadwalkan ulang pada waktu baru.").setView(scheduled).setNegativeButton("Batal",null).setPositiveButton("Jadwalkan",(dialog,w)->{try{event.put("operationType",JSONObject.NULL);event.put("scheduledTime",scheduled.getText().toString());sendDailyAction(operation,event);}catch(JSONException e){showError(e);}}).show();}
                else confirm(operation,"Kirim "+choice+" untuk event “"+event.optString("name")+"” (ID "+event.optLong("id")+")?"+("FORCED_TRIGGER".equals(operation)?" Force run dapat melewati dependency.":""),"FORCED_TRIGGER".equals(operation),()->{try{event.put("operationType",operation);sendDailyAction(operation,event);}catch(JSONException e){showError(e);}});
            });
        }).show();
    }
    private void sendDailyAction(String operation,JSONObject event){
        String path="REPEAT".equals(operation)?"/dailyschedule/scheduledEvent/repeat":"FORCED_TRIGGER".equals(operation)?"/dailyschedule/scheduledEvent/triggerEvent/forcedRun":"/dailyschedule/scheduledEvent/triggerEvent";
        async("Mengirim aksi Daily Schedule…",()->api.actionDaily(path,event),value->toast("Aksi Daily Schedule terkirim."));
    }

    private void renderAudit(){EditText id=edit("eventId yang sudah diketahui", "",1);field(content,"eventId (tidak ada endpoint daftar event)",id);buttonRow("Ambil audit entries",()->{String eventId=id.getText().toString().trim();if(eventId.isEmpty()){toast("eventId wajib diisi.");return;}async("Mengambil audit…",()->api.auditEntries(eventId),value->{if(value instanceof JSONArray){JSONArray arr=(JSONArray)value;for(int i=0;i<arr.length();i++){JSONObject row=arr.optJSONObject(i);if(row!=null)card("Audit entry "+(i+1),row.toString(),()->detailDialog("Audit JSON",row));}if(arr.length()==0)card("Tidak ada entry","Request berhasil, tetapi tidak ditemukan entry untuk eventId ini.",null);}else card("Audit response",String.valueOf(value),null);});});}

    private void renderUpload(){EditText participant=edit("DEFAULT_PARTICIPANT","DEFAULT_PARTICIPANT",1),role=edit("Administration", "Administration",1),folder=edit("dashboard","dashboard",1);field(content,"Participant",participant);field(content,"Role",role);field(content,"Sub-path upload",folder);buttonRow("Pilih file dan upload…",()->{Intent intent=new Intent(Intent.ACTION_OPEN_DOCUMENT);intent.addCategory(Intent.CATEGORY_OPENABLE);intent.setType("*/*");startActivityForResult(intent,PICK_FILE);});uploadParticipant=participant;uploadRole=role;uploadFolder=folder;}
    private EditText uploadParticipant,uploadRole,uploadFolder;
    @Override protected void onActivityResult(int requestCode,int resultCode,Intent data){super.onActivityResult(requestCode,resultCode,data);if(requestCode!=PICK_FILE||resultCode!=RESULT_OK||data==null||data.getData()==null)return;Uri uri=data.getData();String participant=uploadParticipant==null?"DEFAULT_PARTICIPANT":uploadParticipant.getText().toString();String role=uploadRole==null?"Administration":uploadRole.getText().toString();String folder=uploadFolder==null?"dashboard":uploadFolder.getText().toString();async("Mengupload file…",()->{String filename=queryDisplayName(uri);java.io.File temp=java.io.File.createTempFile("akun-upload-",".tmp",getCacheDir());try(InputStream in=getContentResolver().openInputStream(uri);java.io.FileOutputStream out=new java.io.FileOutputStream(temp)){if(in==null)throw new IOException("File tidak bisa dibuka.");byte[] b=new byte[16*1024];int n;while((n=in.read(b))!=-1)out.write(b,0,n);}try{return api.upload(temp,filename,folder,participant,role).body;}finally{temp.delete();}},value->card("Upload selesai",String.valueOf(value),null));}
    private String queryDisplayName(Uri uri){try(android.database.Cursor cursor=getContentResolver().query(uri,new String[]{android.provider.OpenableColumns.DISPLAY_NAME},null,null,null)){if(cursor!=null&&cursor.moveToFirst())return cursor.getString(0);}catch(Exception ignored){}String path=uri.getLastPathSegment();return path==null?"upload.bin":path.replaceAll(".*/","");}

    private void loadUsers(){async("Memuat user…",()->api.users(),value->{JSONArray users=(JSONArray)value;buttonRow("+ Tambah user",()->userForm(null));card("Manajemen user",users.length()+" user · endpoint /api/v2/user",null);for(int i=0;i<users.length();i++){JSONObject row=users.optJSONObject(i);if(row!=null)card(row.optString("name",row.optString("email","-")),row.optString("email","-")+" · @"+row.optString("username","-")+" · ID "+row.optLong("id"),()->userActions(row));}});}
    private void userActions(JSONObject row){new AlertDialog.Builder(this).setTitle(row.optString("email","User")).setItems(new String[]{"Detail","Edit","Hapus"},(d,which)->{if(which==0)detailDialog("Detail user",row);else if(which==1)async("Memuat user terbaru…",()->api.user(row.optLong("id")),v->userForm((JSONObject)v));else confirm("Hapus user","Hapus user "+row.optString("email")+"? Backend hanya mengizinkan future-ready revision.",true,()->async("Menghapus user…",()->{api.deleteUser(row.optLong("id"));return true;},v->loadPage("Manajemen User")));}).show();}
    private void userForm(JSONObject current){boolean editing=current!=null;LinearLayout f=vertical();EditText name=edit("Nama",editing?current.optString("name",""):"",1),username=edit("Username",editing?current.optString("username",""):"",1),email=edit("Email (wajib)",editing?current.optString("email",""):"",android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS),password=edit(editing?"Password baru (opsional)":"Password (wajib)","",android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);field(f,"Nama",name);field(f,"Username",username);field(f,"Email",email);field(f,"Password",password);Spinner activation=spinner(new String[]{"1 — Active","5 — InActive","4 — Suspended","2 — Deactivated"},0);field(f,"Activation type",activation);
        String warning=editing?"PERINGATAN BACKEND: setiap PUT user menimpa PWD dan merusak password lama. Update hanya jika Anda menerima risiko ini. Password kosong pun merusak password.":"Password dikirim ke backend, yang akan melakukan hashing.";
        new AlertDialog.Builder(this).setTitle(editing?"Edit user":"Tambah user").setMessage(warning).setView(f).setNegativeButton("Batal",null).setPositiveButton(editing?"Lanjutkan":"Buat",(d,w)->{Runnable save=()->async("Menyimpan user…",()->api.saveUser(editing?current.optLong("id"):0,current,name.getText().toString(),username.getText().toString(),email.getText().toString(),password.getText().toString(),activationValue(activation.getSelectedItemPosition())),v->loadPage("Manajemen User"));if(editing)confirm("Konfirmasi risiko password", "PUT /api/v2/user diketahui menimpa password lama. Lanjutkan hanya jika perubahan ini memang diinginkan.",true,save);else save.run();}).show();}

    private void renderApiDocs(){String[][] endpoints={{"POST","/api/v1/user/login","Login v1 (email/password form)"},{"POST","/api/v1/user/loginv2","Login v2"},{"GET","/api/v1/akunkeuangan","Daftar akun"},{"POST/PUT","/api/v1/akunkeuangan","Buat/perbarui akun (lifecycleEntity)"},{"GET/POST/PUT","/api/v1/category","Kategori rekening"},{"GET/POST/PUT","/api/v1/transaksikeuangan","Transaksi rekening"},{"GET","/api/v1/integration","Replay settlement (mengubah state)"},{"GET/POST/PUT/DELETE","/api/v2/user","Manajemen user"},{"GET","/event/evententries?eventId=","Audit trail"},{"POST","/fileupload/{folder}","Upload multipart + filter/roles"},{"GET","/dailyschedule/event/scheduled","Daily Schedule: _batch, _scheduleday, Istatus, _business_service"},{"POST","/dailyschedule/scheduledEvent/*","Trigger, forcedRun, repeat"},{"GET","/__akun/ai/config","Status AI server"},{"POST","/__akun/ai/chat","AI chat via gateway server"}};for(String[] e:endpoints)card(e[0]+" "+e[1],e[2],null);card("Aturan payload penting","Create/update akun dan user memerlukan lifecycleEntity.activationType.identActivationType. Update memerlukan lifecycleEntity.identEntity. accountType wajib saat create akun. Saldo/idUser/accountNumber tidak dikirim.",null);}

    private void renderSettings(){EditText host=edit("Host API",apiHost,android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI),ds=edit("Host Daily Schedule",dailyHost,android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI),aiHost=edit("URL server UI/gateway AI",prefs.getString("aiServer",""),android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);field(content,"Host API akun",host);field(content,"Host Daily Schedule",ds);field(content,"Host gateway AI (serve.js)",aiHost);Spinner version=spinner(new String[]{"v1 login","v2 login"},loginV2?1:0);field(content,"Endpoint login",version);Spinner theme=spinner(new String[]{"Gelap","Terang"},prefs.getBoolean("lightTheme",false)?1:0);field(content,"Tema native",theme);buttonRow("Simpan pengaturan",()->{apiHost=ApiClient.trimHost(host.getText().toString(),ApiClient.DEFAULT_API);dailyHost=ApiClient.trimHost(ds.getText().toString(),ApiClient.DEFAULT_DAILY);loginV2=version.getSelectedItemPosition()==1;String aiValue=ApiClient.trimHost(aiHost.getText().toString(),"");prefs.edit().putString("apiHost",apiHost).putString("dailyHost",dailyHost).putString("aiServer",aiValue).putBoolean("loginV2",loginV2).putBoolean("lightTheme",theme.getSelectedItemPosition()==1).apply();makeApi();applyTheme();toast("Pengaturan disimpan.");loadPage("Pengaturan");});buttonRow("Test koneksi API",()->async("Menguji API…",()->api.ping(apiHost,loginV2),v->toast("API merespons HTTP "+((ApiClient.Response)v).status)));buttonRow("Health check (lambat)",()->async("Memeriksa komponen backend…",()->api.health(),v->detailDialog("Health check",new JSONObject(((ApiClient.Response)v).body))));String jwtInfo=jwtInfo();card("Sesi","Identitas: "+identity+"\nHost API: "+apiHost+"\nEndpoint login: "+(loginV2?"v2":"v1")+"\n"+jwtInfo,null);buttonRow("Verifikasi token (GET /api/v1/akunkeuangan/test)",()->async("Memverifikasi token…",()->api.request(apiHost,"GET","/api/v1/akunkeuangan/test",null,null,null,true,null,ApiClient.READ_TIMEOUT),v->toast("Token terverifikasi.")));buttonRow("Salin token JWT",()->{android.content.ClipboardManager clipboard=(android.content.ClipboardManager)getSystemService(CLIPBOARD_SERVICE);clipboard.setPrimaryClip(android.content.ClipData.newPlainText("JWT",token));toast("JWT disalin ke clipboard.");});buttonRow("Keluar",this::logout);buttonRow("Bersihkan semua data UI dan keluar",this::clearAllData);}

    private void renderLogs(){List<ApiClient.LogEntry> entries; synchronized(api.logs){entries=new ArrayList<>(api.logs);}if(entries.isEmpty()){card("Belum ada request","Request native berikutnya akan muncul di sini.",null);return;}buttonRow("Bersihkan log",()->{synchronized(api.logs){api.logs.clear();}loadPage("Log Request");});for(ApiClient.LogEntry row:entries)card(row.method+" "+row.path,"HTTP "+row.status+"\n"+row.body,()->new AlertDialog.Builder(this).setTitle(row.method+" "+row.path).setMessage("HTTP "+row.status+"\n\n"+row.body).setPositiveButton("Tutup",null).show());}

    private void renderAi(){String gateway=prefs.getString("aiServer","");card("Gateway aman","AI memakai gateway `serve.js`. API key/provider secret tetap di server dan tidak disimpan di aplikasi Android.",null);if(gateway.isEmpty()){card("Gateway belum diatur","Masukkan URL server UI/gateway AI pada Pengaturan, misalnya http://192.168.100.10:3000",null);buttonRow("Buka Pengaturan",()->loadPage("Pengaturan"));return;}EditText question=edit("Tulis pertanyaan tentang rekening", "",1);field(content,"Pertanyaan",question);buttonRow("Periksa status AI",()->async("Memeriksa konfigurasi AI…",()->api.aiConfig(),v->detailDialog("Status AI",(JSONObject)v)));buttonRow("Tanya AI",()->{String q=question.getText().toString().trim();if(q.isEmpty()){toast("Tulis pertanyaan terlebih dahulu.");return;}async("AI sedang menganalisis rekening…",()->api.askAi(q,new JSONArray()),v->{JSONObject answer=(JSONObject)v;try{JSONObject safe=new JSONObject().put("answer",answer.optString("answer","(kosong)")).put("provider",answer.optString("provider","")).put("model",answer.optString("model","")).put("stats",answer.optJSONObject("stats"));detailDialog("Jawaban AI",safe);}catch(JSONException e){showError(e);}});});}

    private String jwtInfo(){try{String[] parts=token.split("\\.");if(parts.length!=3)return "JWT aktif · expiry tidak diketahui";String payload=new String(android.util.Base64.decode(parts[1],android.util.Base64.URL_SAFE|android.util.Base64.NO_PADDING|android.util.Base64.NO_WRAP),java.nio.charset.StandardCharsets.UTF_8);JSONObject claims=new JSONObject(payload);long exp=claims.optLong("exp",0);String expires=exp>0?new Date(exp*1000).toString():"tidak diketahui";return "JWT tersedia · sub="+claims.optString("sub","-")+"\nKedaluwarsa: "+expires;}catch(Exception e){return "JWT tersedia · payload tidak dapat dibaca";}}

    private void applyTheme(){if(root==null)return;boolean light=prefs.getBoolean("lightTheme",false);int bg=light?Color.rgb(245,247,250):Color.rgb(15,19,30);int foreground=light?Color.rgb(24,34,50):Color.WHITE;root.setBackgroundColor(bg);content.setBackgroundColor(bg);for(int i=0;i<content.getChildCount();i++){View v=content.getChildAt(i);if(v instanceof TextView)((TextView)v).setTextColor(foreground);else if(v instanceof LinearLayout){LinearLayout card=(LinearLayout)v;card.setBackgroundColor(light?Color.WHITE:Color.rgb(25,32,47));for(int j=0;j<card.getChildCount();j++)if(card.getChildAt(j) instanceof TextView)((TextView)card.getChildAt(j)).setTextColor(foreground);}}}
    private void clearAllData(){new AlertDialog.Builder(this).setTitle("Bersihkan data UI").setMessage("Hapus token, host, akun aktif, dan preferensi aplikasi dari perangkat ini?").setNegativeButton("Batal",null).setPositiveButton("Hapus",(d,w)->{prefs.edit().clear().apply();SecretStore.clearToken(this);token="";identity="";apiHost=ApiClient.DEFAULT_API;dailyHost=ApiClient.DEFAULT_DAILY;selectedAccountId=0;selectedAccount=null;makeApi();showLogin();}).show();}
    private void card(String heading,String body,Runnable click){LinearLayout card=vertical();card.setBackgroundColor(Color.rgb(25,32,47));card.setPadding(dp(16),dp(14),dp(16),dp(14));LinearLayout.LayoutParams cp=params(-1,-2);cp.topMargin=dp(9);content.addView(card,cp);card.addView(text(heading,16,Color.WHITE,true));if(body!=null&&!body.isEmpty()){TextView b=text(body,14,Color.rgb(187,199,217),false);b.setLineSpacing(dp(3),1f);LinearLayout.LayoutParams bp=params(-1,-2);bp.topMargin=dp(7);card.addView(b,bp);}if(click!=null){card.setClickable(true);card.setFocusable(true);card.setOnClickListener(v->click.run());}}
    private void buttonRow(String label,Runnable action){Button b=button(label,action);LinearLayout.LayoutParams p=params(-1,dp(52));p.topMargin=dp(9);content.addView(b,p);}
    private void detailDialog(String title,JSONObject object){new AlertDialog.Builder(this).setTitle(title).setMessage(object==null?"-":object.toString()).setPositiveButton("Tutup",null).show();}
    private void confirm(String title,String warning,boolean danger,Runnable action){new AlertDialog.Builder(this).setTitle(title).setMessage(warning).setNegativeButton("Batal",null).setPositiveButton("Konfirmasi",(d,w)->action.run()).show();}
    private int activationValue(int position){int[] v={1,5,4,2};return v[Math.max(0,Math.min(v.length-1,position))];}
    private void logout(){prefs.edit().remove("identity").remove("selectedAccount").apply();SecretStore.clearToken(this);token="";identity="";selectedAccount=null;selectedAccountId=0;makeApi();showLogin();}

    @Override public void onBackPressed(){if(!"Dashboard".equals(page)&&!token.isEmpty())loadPage("Dashboard");else new AlertDialog.Builder(this).setMessage("Keluar dari aplikasi?").setNegativeButton("Batal",null).setPositiveButton("Keluar",(d,w)->finish()).show();}
    @Override protected void onDestroy(){io.shutdownNow();super.onDestroy();}

    private interface IoTask { Object run() throws Exception; }
    private interface UiTask { void run(Object value); }
}
