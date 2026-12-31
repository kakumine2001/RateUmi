package dev.kakumine.rateumi;

import java.math.BigDecimal;
import java.nio.file.*;
import java.util.*;

public final class ExchangeTest {
  public static void main(String[] args) throws Exception {
    Path root = Path.of("android/app/src/main/assets");
    String catalog = Files.readString(root.resolve("Currencies.json"));
    String bundled = Files.readString(root.resolve("Rates.json"));
    Exchange e = new Exchange(catalog, bundled, null, "Asia/Tokyo", Locale.CHINA);
    assert e.currencies.size() == 24 && e.target.equals("JPY");
    try {
      new Exchange.Table("{\"base\":\"EUR\",\"rates\":{}}", e.currencies.keySet());
      throw new AssertionError();
    } catch (org.json.JSONException expected) {
    }
    for (String source : e.currencies.keySet())
      for (String dest : e.currencies.keySet()) {
        for (int period : new int[] {7, 30, 90}) {
          List<Exchange.Point> points = e.table.series(source, dest, period);
          assert points.size() > 1;
          assert !points.get(0).date().isBefore(e.table.days.lastKey().minusDays(period));
          assert points.get(points.size() - 1).date().equals(e.table.days.lastKey());
          System.out.println(
              source
                  + " "
                  + dest
                  + " "
                  + period
                  + " "
                  + points.size()
                  + " "
                  + Exchange.format(e.table.convert(new BigDecimal("1000"), source, dest), 6));
        }
      }
    assert Exchange.clean("１２０．３").equals("120.3");
    assert Exchange.clean("1,234.56").equals("1234.56");
    assert Exchange.clean("1.234,56").equals("1234.56");
    assert Exchange.clean("12345678901234.123456789").equals("123456789012.12345678");
    assert Exchange.clean("").isEmpty();
    assert Exchange.clean(".").equals("0.");
    assert Exchange.format(new BigDecimal("0.000051"), 2).equals("0.0001");
    for (int i = 0; i < 50; i++) {
      e.activate("JPY");
      e.activate("USD");
    }
    assert e.display("USD").equals("1,000.00");
    e.remove("USD");
    e.remove("JPY");
    assert e.cards.size() == 1 && e.target == null;
    e.set("USD", null);
    e.set("EUR", "USD");
    assert e.target.equals("EUR");
    for (int i = 0; i < 50; i++) {
      e.amount = BigDecimal.valueOf(i);
      e.record();
      e.record();
    }
    Exchange restored = new Exchange(catalog, bundled, e.save(), "America/New_York", Locale.US);
    assert restored.records.size() == 40
        && restored.cards.equals(e.cards)
        && restored.language.equals("zh");
    if (args.length > 0)
      new Exchange.Table(Files.readString(Path.of(args[0])), e.currencies.keySet());
  }
}
