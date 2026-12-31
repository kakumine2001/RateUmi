package dev.kakumine.kaenami;

import java.math.BigDecimal;
import java.math.MathContext;
import java.math.RoundingMode;
import java.text.DecimalFormat;
import java.text.DecimalFormatSymbols;
import java.text.Normalizer;
import java.time.LocalDate;
import java.util.*;
import org.json.*;

final class Exchange {
  static final MathContext PRECISION = MathContext.DECIMAL128;

  record Unit(String code, String symbol, String flag, String zh) {}

  record Point(LocalDate date, BigDecimal rate) {
    double value() {
      return rate.doubleValue();
    }

    String price() {
      return format(rate, Math.min(10, Math.max(2, 5 - (int) Math.floor(Math.log10(value())))));
    }
  }

  static final class Table {
    final TreeMap<LocalDate, Map<String, BigDecimal>> days = new TreeMap<>();

    Table(String raw, Set<String> codes) throws JSONException {
      JSONObject response = new JSONObject(raw);
      if (!"EUR".equals(response.getString("base"))) throw new JSONException("Expected EUR");
      JSONObject rates = response.getJSONObject("rates");
      Iterator<String> keys = rates.keys();
      while (keys.hasNext()) {
        String key = keys.next();
        try {
          LocalDate day = LocalDate.parse(key);
          JSONObject source = rates.getJSONObject(key);
          Map<String, BigDecimal> row = new HashMap<>();
          for (String code : codes) {
            BigDecimal price =
                "EUR".equals(code) ? BigDecimal.ONE : new BigDecimal(source.get(code).toString());
            if (price.signum() > 0) row.put(code, price);
          }
          if (row.size() == codes.size()) days.put(day, row);
        } catch (JSONException | NumberFormatException | java.time.DateTimeException ignored) {
          // Holidays and incomplete quotes must never be mixed with another day.
        }
      }
      if (days.size() < 20) throw new JSONException("Insufficient history");
    }

    BigDecimal convert(BigDecimal amount, String base, String code) {
      Map<String, BigDecimal> latest = days.lastEntry().getValue();
      return amount.multiply(latest.get(code)).divide(latest.get(base), PRECISION);
    }

    List<Point> series(String base, String target, int period) {
      List<Point> points = new ArrayList<>();
      days.tailMap(days.lastKey().minusDays(period))
          .forEach(
              (date, row) ->
                  points.add(new Point(date, row.get(target).divide(row.get(base), PRECISION))));
      return points;
    }
  }

  final Map<String, Unit> currencies = new LinkedHashMap<>();
  final List<String> cards = new ArrayList<>();
  final List<String> records = new ArrayList<>();
  Table table;
  String base = "USD", target, language;
  BigDecimal amount = new BigDecimal("1000");
  boolean converted = false, motion = true;
  int period = 30, places = 2;

  Exchange(String catalog, String bundled, String saved, String zone, Locale locale)
      throws JSONException {
    JSONArray list = new JSONArray(catalog);
    Map<String, String> regions = new HashMap<>();
    for (int i = 0; i < list.length(); i++) {
      JSONObject item = list.getJSONObject(i);
      String code = item.getString("code");
      currencies.put(
          code,
          new Unit(code, item.getString("symbol"), item.getString("flag"), item.getString("zh")));
      JSONArray locations = item.getJSONArray("locations");
      for (int j = 0; j < locations.length(); j++) regions.put(locations.getString(j), code);
    }
    table = new Table(bundled, currencies.keySet());
    String local = regions.getOrDefault(zone, regions.get(locale.getCountry()));
    target = local == null || local.equals("USD") ? "EUR" : local;
    language =
        Arrays.asList("zh", "ja").contains(locale.getLanguage()) ? locale.getLanguage() : "en";
    cards.add(base);
    cards.add(target);
    if (saved != null) {
      try {
        JSONObject obj = new JSONObject(saved);
        List<String> restored = new ArrayList<>();
        JSONArray codes = obj.getJSONArray("cards");
        for (int i = 0; i < codes.length(); i++) {
          String code = codes.getString(i);
          if (currencies.containsKey(code) && !restored.contains(code)) restored.add(code);
        }
        if (!restored.contains(obj.getString("base"))) return;
        amount = new BigDecimal(obj.getString("amount"));
        cards.clear();
        cards.addAll(restored);
        base = obj.getString("base");
        target = obj.optString("target", "");
        if (!cards.contains(target) || base.equals(target)) target = alternate();
        language = obj.optString("language", language);
        motion = obj.optBoolean("motion", true);
        converted = obj.optBoolean("converted", false);
        places = obj.optInt("places", 2);
        period = obj.optInt("period", 30);
        JSONArray history = obj.getJSONArray("records");
        for (int i = 0; i < history.length(); i++) records.add(history.getString(i));
      } catch (JSONException | NumberFormatException ignored) {
      }
    }
  }

  String save() {
    try {
      return new JSONObject()
          .put("cards", new JSONArray(cards))
          .put("records", new JSONArray(records))
          .put("base", base)
          .put("target", target)
          .put("amount", amount.toPlainString())
          .put("converted", converted)
          .put("language", language)
          .put("period", period)
          .put("places", places)
          .put("motion", motion)
          .toString();
    } catch (JSONException impossible) {
      throw new IllegalStateException(impossible);
    }
  }

  String alternate() {
    for (String code : cards) if (!code.equals(base)) return code;
    return null;
  }

  void activate(String code) {
    if (code.equals(base) || !cards.contains(code)) return;
    amount = table.convert(amount, base, code);
    target = base;
    base = code;
    converted = true;
  }

  void remove(String code) {
    int i = cards.indexOf(code);
    if (cards.size() < 2 || i < 0) return;
    if (code.equals(base)) activate(cards.get(i + 1 < cards.size() ? i + 1 : i - 1));
    cards.remove(code);
    if (code.equals(target)) target = alternate();
  }

  void set(String code, String old) {
    if (cards.contains(code)) return;
    if (old == null) {
      cards.add(code);
      if (target == null) target = code;
    } else {
      cards.set(cards.indexOf(old), code);
      if (old.equals(base)) base = code;
      if (old.equals(target)) target = code;
    }
  }

  static String clean(String raw) {
    String s = Normalizer.normalize(raw, Normalizer.Form.NFKC).replaceAll("[^0-9.,]", "");
    int comma = s.lastIndexOf(','), dot = s.lastIndexOf('.');
    if (comma >= 0 && dot >= 0) s = s.replace(comma < dot ? "," : ".", "");
    else if (s.matches("[0-9]{1,3}(,[0-9]{3})+")) s = s.replace(",", "");
    s = s.replace(',', '.');
    if (s.startsWith(".")) s = "0" + s;
    String[] parts = s.split("\\.", 2);
    String whole = parts[0].replaceFirst("^0+(?=[0-9])", "");
    String result = whole.substring(0, Math.min(12, whole.length()));
    if (parts.length == 1) return result;
    String fraction = parts[1].replace(".", "");
    return result + "." + fraction.substring(0, Math.min(8, fraction.length()));
  }

  static String format(BigDecimal value, int digits) {
    while (digits < 10
        && value.signum() != 0
        && value.setScale(digits, RoundingMode.HALF_UP).signum() == 0) digits++;
    DecimalFormat f = new DecimalFormat("#,##0", DecimalFormatSymbols.getInstance(Locale.US));
    f.setRoundingMode(RoundingMode.HALF_UP);
    f.setMinimumFractionDigits(digits);
    f.setMaximumFractionDigits(digits);
    return f.format(value);
  }

  String display(String code) {
    if (code.equals(base) && !converted)
      return format(amount, Math.max(0, amount.stripTrailingZeros().scale()));
    return format(table.convert(amount, base, code), places);
  }

  void record() {
    if (cards.size() < 2) return;
    StringBuilder text = new StringBuilder(display(base) + " " + base);
    for (String code : cards)
      if (!code.equals(base)) text.append("  ·  ").append(display(code)).append(" ").append(code);
    if (records.isEmpty() || !records.get(0).contentEquals(text)) records.add(0, text.toString());
    if (records.size() > 40) records.remove(40);
  }
}
