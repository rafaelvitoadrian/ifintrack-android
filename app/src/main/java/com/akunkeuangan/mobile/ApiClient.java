package com.akunkeuangan.mobile;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/** Native REST client. Endpoint paths and payload contracts mirror the web UI. */
final class ApiClient {
    static final String DEFAULT_API = "http://192.168.100.210:9090";
    static final String DEFAULT_DAILY = "http://192.168.100.210:9091";
    static final String DEFAULT_AI = "";
    static final int READ_TIMEOUT = 30_000;
    static final int WRITE_TIMEOUT = 240_000;

    final String apiHost;
    final String dailyHost;
    final String token;
    final String identity;
    final boolean loginV2;
    final String aiServer;
    final List<LogEntry> logs = new ArrayList<>();
    private UserHeaders dailyUserHeaders;

    ApiClient(String apiHost, String dailyHost, String token, String identity, boolean loginV2, String aiServer) {
        this.apiHost = trimHost(apiHost, DEFAULT_API);
        this.dailyHost = trimHost(dailyHost, DEFAULT_DAILY);
        this.token = token == null ? "" : token;
        this.identity = identity == null ? "" : identity.trim();
        this.loginV2 = loginV2;
        this.aiServer = trimHost(aiServer, "");
    }

    static String trimHost(String value, String fallback) {
        String host = value == null ? "" : value.trim();
        if (host.isEmpty()) host = fallback;
        if (!host.isEmpty() && !host.matches("(?i)^https?://.*")) host = "http://" + host;
        while (host.endsWith("/")) host = host.substring(0, host.length() - 1);
        return host;
    }

    JSONObject login(String host, String email, String password, boolean v2) throws IOException, JSONException {
        Map<String, String> form = new LinkedHashMap<>();
        form.put("email", email);
        form.put("password", password);
        return json(request(trimHost(host, DEFAULT_API), "POST", v2 ? "/api/v1/user/loginv2" : "/api/v1/user/login",
                null, null, form, false, null, 8_000));
    }

    Response ping(String host, boolean v2) throws IOException {
        Map<String, String> form = new LinkedHashMap<>();
        form.put("email", "__akun_ping__");
        form.put("password", "__akun_ping__");
        try {
            return request(trimHost(host, DEFAULT_API), "POST", v2 ? "/api/v1/user/loginv2" : "/api/v1/user/login",
                    null, null, form, false, null, 8_000);
        } catch (ApiException e) {
            if (e.status > 0) return new Response(e.status, e.body, null);
            throw e;
        }
    }

    Response health() throws IOException {
        return request(apiHost, "GET", "/actuator/health", null, null, null, true, null, 60_000);
    }

    JSONArray accounts() throws IOException, JSONException { return arrayField(json(request(apiHost, "GET", "/api/v1/akunkeuangan", null, null, null, true, null, READ_TIMEOUT)), "data"); }
    JSONObject account(long id) throws IOException, JSONException { return json(request(apiHost, "GET", "/api/v1/akunkeuangan/" + id, null, null, null, true, null, READ_TIMEOUT)); }
    JSONObject createAccount(String name, String description, long accountType, int activation) throws IOException, JSONException {
        JSONObject body = new JSONObject(); body.put("name", name.trim()); putNullable(body, "description", description);
        body.put("accountType", accountType); body.put("lifecycleEntity", lifecycleCreate(activation));
        return json(request(apiHost, "POST", "/api/v1/akunkeuangan", null, body, null, true, null, WRITE_TIMEOUT));
    }
    JSONObject updateAccount(JSONObject current, String name, String description, int activation) throws IOException, JSONException {
        JSONObject body = new JSONObject(); body.put("name", name.trim()); putNullable(body, "description", description);
        body.put("lifecycleEntity", lifecycleUpdate(current, activation));
        return json(request(apiHost, "PUT", "/api/v1/akunkeuangan", null, body, null, true, null, WRITE_TIMEOUT));
    }

    JSONArray categories(long accountId) throws IOException, JSONException { return arrayField(json(request(apiHost, "GET", "/api/v1/category/lists", query("idAkun", accountId), null, null, true, null, READ_TIMEOUT)), "data"); }
    JSONObject category(long accountId, long id) throws IOException, JSONException { return json(request(apiHost, "GET", "/api/v1/category/detail", query("idAkun", accountId, "idC", id), null, null, true, null, READ_TIMEOUT)); }
    JSONObject saveCategory(long accountId, long id, String name, int type) throws IOException, JSONException {
        JSONObject body = new JSONObject(); if (id > 0) body.put("id", id); body.put("category_name", name.trim()); body.put("category_type", type);
        body.put("akunKeuangan", new JSONObject().put("id", accountId));
        return json(request(apiHost, id > 0 ? "PUT" : "POST", "/api/v1/category", null, body, null, true, null, WRITE_TIMEOUT));
    }

    JSONArray transactions(long accountId) throws IOException, JSONException { return arrayField(json(request(apiHost, "GET", "/api/v1/transaksikeuangan/lists", query("idAkun", accountId), null, null, true, null, READ_TIMEOUT)), "data"); }
    JSONObject transaction(long accountId, long id) throws IOException, JSONException {
        JSONObject wrapper = json(request(apiHost, "GET", "/api/v1/transaksikeuangan/detail", query("idAkun", accountId, "idTk", id), null, null, true, null, READ_TIMEOUT));
        Object value = wrapper.opt("data"); return value instanceof JSONObject ? (JSONObject) value : new JSONObject();
    }
    JSONObject saveTransaction(long accountId, long id, String name, String description, int type, double amount,
                               String dateIso, long categoryId, String externalReference) throws IOException, JSONException {
        JSONObject body = new JSONObject(); if (id > 0) body.put("id", id);
        body.put("name", name.trim()); putNullable(body, "description", description); body.put("jenis", type);
        body.put("nominal", amount); body.put("transactionDate", dateIso); body.put("idAkunKeuangan", accountId);
        body.put("category", categoryId > 0 ? new JSONObject().put("id", categoryId) : JSONObject.NULL);
        if (id == 0) putNullable(body, "externalreference", externalReference);
        return json(request(apiHost, id > 0 ? "PUT" : "POST", "/api/v1/transaksikeuangan", null, body, null, true, null, WRITE_TIMEOUT));
    }

    JSONArray users() throws IOException, JSONException { return arrayField(json(request(apiHost, "GET", "/api/v2/user", null, null, null, true, null, READ_TIMEOUT)), "data"); }
    JSONObject user(long id) throws IOException, JSONException { return json(request(apiHost, "GET", "/api/v2/user/" + id, null, null, null, true, null, READ_TIMEOUT)); }
    JSONObject saveUser(long id, JSONObject current, String name, String username, String email, String password, int activation) throws IOException, JSONException {
        JSONObject body = new JSONObject(); putNullable(body, "name", name); putNullable(body, "username", username); body.put("email", email.trim());
        if (id == 0) {
            if (password == null || password.isEmpty()) throw new IllegalArgumentException("Password wajib diisi.");
            body.put("password", password); body.put("lifecycleEntity", lifecycleCreate(activation));
            return json(request(apiHost, "POST", "/api/v2/user", null, body, null, true, null, WRITE_TIMEOUT));
        }
        if (password != null && !password.isEmpty()) body.put("password", password);
        body.put("lifecycleEntity", lifecycleUpdate(current, activation));
        return json(request(apiHost, "PUT", "/api/v2/user", null, body, null, true, null, WRITE_TIMEOUT));
    }
    void deleteUser(long id) throws IOException, JSONException {
        JSONObject master = user(id);
        List<Long> candidates = new ArrayList<>(); candidates.add(id);
        if (master.optLong("identRevision") > 0 && master.optLong("identRevision") != id) candidates.add(master.optLong("identRevision"));
        List<String> failures = new ArrayList<>();
        for (Long candidate : candidates) {
            JSONObject row;
            try { row = user(candidate); } catch (IOException e) { failures.add("#" + candidate + ": " + e.getMessage()); continue; }
            JSONObject state = row.optJSONObject("revisionState");
            boolean ready = state != null && state.optBoolean("ready") && row.isNull("revisionEffectiveFrom") && row.isNull("revisionEffectiveTo");
            if (!ready) { failures.add("#" + candidate + " bukan future-ready revision"); continue; }
            request(apiHost, "DELETE", "/api/v2/user/" + candidate, null, null, null, true, null, WRITE_TIMEOUT);
            return;
        }
        throw new ApiException("Backend menolak hapus user: " + String.join("; ", failures), 500, null);
    }

    JSONObject replayIntegration() throws IOException, JSONException {
        return json(request(apiHost, "GET", "/api/v1/integration", null, null, null, true, null, WRITE_TIMEOUT));
    }
    Object auditEntries(String eventId) throws IOException, JSONException {
        return jsonOrArray(request(apiHost, "GET", "/event/evententries", query("eventId", eventId), null, null, true, null, READ_TIMEOUT));
    }

    Response upload(File file, String folder, String participant, String role) throws IOException {
        return upload(file, file.getName(), folder, participant, role);
    }
    Response upload(File file, String filename, String folder, String participant, String role) throws IOException {
        String boundary = "----AkunAndroid" + System.currentTimeMillis();
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("filter", "PARTICIPANT:" + (participant == null || participant.trim().isEmpty() ? "DEFAULT_PARTICIPANT" : participant.trim()));
        headers.put("roles", role == null || role.isEmpty() ? "Administration" : role);
        return multipart(apiHost, "/fileupload/" + encode(folder == null || folder.trim().isEmpty() ? "dashboard" : folder.trim()), file, filename, boundary, headers);
    }

    Response dailyPing() throws IOException { return dailyRequest("GET", "/dailyschedule/ping", null, null, null, 6_000); }
    JSONArray businessServices() throws IOException, JSONException { return rows(jsonOrArray(dailyRequest("GET", "/dailyschedule/business-services", null, null, null, READ_TIMEOUT))); }
    JSONArray eventActions() throws IOException, JSONException { return rows(jsonOrArray(dailyRequest("GET", "/dailyschedule/daily-schedule-event-actions", null, null, null, READ_TIMEOUT))); }
    JSONArray scheduledEvents(String day, List<String> statuses, String businessService, int maxItems) throws IOException, JSONException {
        Map<String, String> q = new LinkedHashMap<>(); q.put("_batch", "5"); q.put("_maxItems", String.valueOf(maxItems));
        if (day != null && !day.isEmpty()) q.put("_scheduleday", day.replace("-", ""));
        if (statuses != null && !statuses.isEmpty()) q.put("Istatus", String.join(",", statuses));
        q.put("_business_service", businessService == null || businessService.isEmpty() ? "1" : businessService);
        Response response = dailyRequest("GET", "/dailyschedule/event/scheduled", q, null, null, READ_TIMEOUT);
        return parseColumnar(response.body);
    }
    JSONObject scheduledEvent(long id) throws IOException, JSONException { return json(dailyRequest("GET", "/dailyschedule/scheduledEvent/" + id, null, null, null, READ_TIMEOUT)); }
    Response actionDaily(String path, JSONObject payload) throws IOException, JSONException {
        return dailyRequest("POST", path, null, payload, null, WRITE_TIMEOUT);
    }

    JSONObject aiConfig() throws IOException, JSONException { return json(request(aiServer, "GET", "/__akun/ai/config", null, null, null, false, null, READ_TIMEOUT)); }
    JSONObject askAi(String question, JSONArray history) throws IOException, JSONException {
        JSONObject body = new JSONObject(); body.put("target", apiHost); body.put("token", token); body.put("question", question); body.put("history", history);
        return json(request(aiServer, "POST", "/__akun/ai/chat", null, body, null, false, null, WRITE_TIMEOUT));
    }

    private Response dailyRequest(String method, String path, Map<String, String> query, JSONObject body, Map<String, String> extra, int timeout) throws IOException {
        UserHeaders identityHeaders = dailyHeaders();
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("user", identityHeaders.username);
        headers.put("roles", "ADMIN:USER");
        headers.put("filter", "Participant:AKN/" + identityHeaders.username + ",EffectiveUserIdent:" + identityHeaders.id +
                ",EffectiveUserAccountIdent:" + identityHeaders.id + ",EffectivePermissionProfileIdent:" + identityHeaders.id + ",IsAdmin:false");
        if (extra != null) headers.putAll(extra);
        return request(dailyHost, method, path, query, body, null, false, headers, timeout);
    }

    private synchronized UserHeaders dailyHeaders() throws IOException {
        if (dailyUserHeaders != null) return dailyUserHeaders;
        JSONArray list;
        try { list = users(); } catch (JSONException e) { throw new IOException("Respons user tidak valid untuk header Daily Schedule.", e); }
        for (int i = 0; i < list.length(); i++) {
            JSONObject user = list.optJSONObject(i);
            if (user != null && identity.equalsIgnoreCase(user.optString("email", "").trim())) {
                String username = user.optString("username", "").trim().toUpperCase(java.util.Locale.ROOT);
                String id = user.optString("id", "").trim();
                if (username.isEmpty() || id.isEmpty()) throw new IOException("Record user login tidak memiliki username atau id.");
                dailyUserHeaders = new UserHeaders(username, id);
                return dailyUserHeaders;
            }
        }
        throw new IOException("User login tidak ditemukan di GET /api/v2/user; header Daily Schedule tidak dibuat.");
    }

    private Response multipart(String host, String path, File file, String filename, String boundary, Map<String, String> customHeaders) throws IOException {
        HttpURLConnection connection = open(host, path, null, "POST", WRITE_TIMEOUT);
        connection.setDoOutput(true);
        connection.setRequestProperty("Content-Type", "multipart/form-data; boundary=" + boundary);
        setCommonHeaders(connection, true, customHeaders);
        try (java.io.OutputStream out = connection.getOutputStream(); FileInputStream in = new FileInputStream(file)) {
            filename = (filename == null ? file.getName() : filename).replace("\"", "").replace("\r", "").replace("\n", "");
            out.write(("--" + boundary + "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"" + filename + "\"\r\nContent-Type: application/octet-stream\r\n\r\n").getBytes(StandardCharsets.UTF_8));
            byte[] buffer = new byte[16 * 1024]; int count;
            while ((count = in.read(buffer)) != -1) out.write(buffer, 0, count);
            out.write(("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8));
        }
        return finish(connection, "POST", path);
    }

    Response request(String host, String method, String path, Map<String, String> query, JSONObject body,
                             Map<String, String> form, boolean auth, Map<String, String> headers, int timeout) throws IOException {
        HttpURLConnection connection = open(host, path, query, method, timeout);
        setCommonHeaders(connection, auth, headers);
        if (form != null) {
            connection.setDoOutput(true);
            connection.setRequestProperty("Content-Type", "application/x-www-form-urlencoded;charset=UTF-8");
            StringBuilder encoded = new StringBuilder();
            for (Map.Entry<String, String> entry : form.entrySet()) {
                if (encoded.length() > 0) encoded.append('&');
                encoded.append(encode(entry.getKey())).append('=').append(encode(entry.getValue()));
            }
            connection.getOutputStream().write(encoded.toString().getBytes(StandardCharsets.UTF_8));
        } else if (body != null) {
            connection.setDoOutput(true);
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
            connection.getOutputStream().write(body.toString().getBytes(StandardCharsets.UTF_8));
        }
        return finish(connection, method, path);
    }

    private HttpURLConnection open(String host, String path, Map<String, String> query, String method, int timeout) throws IOException {
        StringBuilder url = new StringBuilder(trimHost(host, "")).append(path);
        if (query != null && !query.isEmpty()) {
            url.append('?'); boolean first = true;
            for (Map.Entry<String, String> entry : query.entrySet()) {
                if (entry.getValue() == null) continue;
                if (!first) url.append('&'); first = false;
                url.append(encode(entry.getKey())).append('=').append(encode(entry.getValue()));
            }
        }
        HttpURLConnection connection = (HttpURLConnection) new URL(url.toString()).openConnection();
        connection.setRequestMethod(method);
        connection.setConnectTimeout(Math.min(timeout, 20_000));
        connection.setReadTimeout(timeout);
        connection.setUseCaches(false);
        connection.setRequestProperty("Accept", "*/*");
        return connection;
    }

    private void setCommonHeaders(HttpURLConnection connection, boolean auth, Map<String, String> headers) {
        if (auth && !token.isEmpty()) connection.setRequestProperty("Authorization", "Bearer " + token);
        if (headers != null) for (Map.Entry<String, String> header : headers.entrySet()) connection.setRequestProperty(header.getKey(), header.getValue());
    }

    private Response finish(HttpURLConnection connection, String method, String path) throws IOException {
        int status = connection.getResponseCode();
        InputStream input = status >= 400 ? connection.getErrorStream() : connection.getInputStream();
        String body = "";
        if (input != null) {
            try (InputStream in = input; ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                byte[] buffer = new byte[8192]; int n;
                while ((n = in.read(buffer)) != -1) out.write(buffer, 0, n);
                body = out.toString(StandardCharsets.UTF_8.name());
            }
        }
        connection.disconnect();
        synchronized (logs) {
            logs.add(0, new LogEntry(method, path, status, body));
            if (logs.size() > 200) logs.remove(logs.size() - 1);
        }
        Response response = new Response(status, body, connection.getContentType());
        if (status < 200 || status >= 300) throw new ApiException(extractError(body, status, method, path), status, body);
        return response;
    }

    private String extractError(String body, int status, String method, String path) {
        try {
            JSONObject json = new JSONObject(body);
            String message = json.optString("error", json.optString("message", json.optString("detail", "")));
            if (!message.isEmpty()) return message;
        } catch (Exception ignored) { }
        return body == null || body.trim().isEmpty() ? "HTTP " + status + " pada " + method + " " + path : body;
    }

    static JSONObject json(Response response) throws JSONException {
        String body = response == null || response.body == null ? "" : response.body.trim();
        if (body.isEmpty()) return new JSONObject();
        return new JSONObject(body);
    }
    static Object jsonOrArray(Response response) throws JSONException {
        String body = response == null || response.body == null ? "" : response.body.trim();
        if (body.isEmpty()) return new JSONArray();
        if (body.startsWith("[")) return new JSONArray(body);
        if (body.startsWith("{")) return new JSONObject(body);
        return body;
    }
    static JSONArray arrayField(JSONObject object, String key) {
        JSONArray array = object.optJSONArray(key); return array == null ? new JSONArray() : array;
    }
    static JSONArray rows(Object data) {
        if (data instanceof JSONArray) return (JSONArray) data;
        if (data instanceof JSONObject) {
            JSONObject object = (JSONObject) data;
            for (String key : new String[]{"data", "rows", "records", "content", "items", "result"}) {
                JSONArray found = object.optJSONArray(key); if (found != null) return found;
            }
            JSONArray single = new JSONArray(); single.put(object); return single;
        }
        return new JSONArray();
    }
    static JSONArray parseColumnar(String text) throws JSONException {
        JSONArray result = new JSONArray();
        if (text == null || text.trim().isEmpty()) return result;
        String[] lines = text.split("\\r?\\n");
        if (lines.length < 2) return result;
        String[] descriptors = lines[0].split("\\t", -1);
        List<String> names = new ArrayList<>(); List<Integer> types = new ArrayList<>();
        for (String descriptor : descriptors) {
            int start = descriptor.indexOf("Name="); int type = descriptor.indexOf(";Type=");
            if (start < 0 || type < 0) { names.add(descriptor); types.add(1); continue; }
            names.add(descriptor.substring(start + 5, type));
            int end = descriptor.indexOf(';', type + 6);
            String number = end < 0 ? descriptor.substring(type + 6) : descriptor.substring(type + 6, end);
            int colType = 1; try { colType = Integer.parseInt(number); } catch (Exception ignored) { }
            types.add(colType);
        }
        for (int line = 1; line < lines.length; line++) {
            if (lines[line].isEmpty()) continue;
            String[] values = lines[line].split("\\t", -1);
            JSONObject row = new JSONObject();
            for (int col = 0; col < names.size(); col++) {
                String value = col < values.length ? values[col] : "";
                Object parsed = value;
                if (!value.isEmpty() && types.get(col) == 4) try { parsed = Long.parseLong(value); } catch (Exception ignored) { }
                row.put(names.get(col), parsed);
            }
            result.put(row);
        }
        return result;
    }

    static JSONObject lifecycleCreate(int activation) throws JSONException {
        return new JSONObject().put("activationType", new JSONObject().put("identActivationType", activation));
    }
    static JSONObject lifecycleUpdate(JSONObject record, int activation) throws JSONException {
        long id = record == null ? 0 : record.optLong("id");
        if (id <= 0) throw new IllegalArgumentException("Record tidak memiliki id; lifecycleEntity.identEntity wajib.");
        JSONObject lifecycle = new JSONObject().put("identEntity", id).put("activationType", new JSONObject().put("identActivationType", activation));
        if (record.has("identRevision") && !record.isNull("identRevision")) lifecycle.put("identRevision", record.optLong("identRevision"));
        return lifecycle;
    }
    static void putNullable(JSONObject object, String key, String value) throws JSONException {
        if (value == null || value.trim().isEmpty()) object.remove(key);
        else object.put(key, value.trim());
    }
    static Map<String, String> query(Object... pairs) {
        Map<String, String> result = new LinkedHashMap<>();
        for (int i = 0; i + 1 < pairs.length; i += 2) result.put(String.valueOf(pairs[i]), String.valueOf(pairs[i + 1]));
        return result;
    }
    static String encode(String value) {
        try { return URLEncoder.encode(value == null ? "" : value, "UTF-8"); }
        catch (Exception e) { return ""; }
    }
    static String display(JSONObject value, String key) {
        Object result = value == null ? null : value.opt(key);
        return result == null || result == JSONObject.NULL ? "-" : String.valueOf(result);
    }
    static String money(double value) {
        java.text.NumberFormat format = java.text.NumberFormat.getCurrencyInstance(new java.util.Locale("id", "ID"));
        format.setMaximumFractionDigits(0); return format.format(value);
    }

    static final class Response { final int status; final String body; final String contentType; Response(int status, String body, String type) { this.status = status; this.body = body == null ? "" : body; this.contentType = type; } }
    static final class LogEntry { final String method; final String path; final int status; final String body; LogEntry(String method, String path, int status, String body) { this.method = method; this.path = path; this.status = status; this.body = body; } }
    static final class ApiException extends IOException { final int status; final String body; ApiException(String message, int status, String body) { super(message); this.status = status; this.body = body; } }
    private static final class UserHeaders { final String username; final String id; UserHeaders(String username, String id) { this.username = username; this.id = id; } }
}
