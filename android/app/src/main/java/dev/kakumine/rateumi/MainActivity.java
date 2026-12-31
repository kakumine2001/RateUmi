package dev.kakumine.rateumi;

import static android.view.ViewGroup.LayoutParams.*;

import android.app.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.net.*;
import android.os.Bundle;
import android.text.*;
import android.text.method.DigitsKeyListener;
import android.view.*;
import android.view.inputmethod.*;
import android.widget.*;
import java.io.*;
import java.math.BigDecimal;
import java.net.*;
import java.nio.file.Files;
import java.time.*;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.IntConsumer;
import org.json.JSONException;

public final class MainActivity extends Activity {
  static final int INK = 0xff0c0c0f,
      PANEL = 0xff202024,
      ORANGE = 0xffff6715,
      WHITE = Color.WHITE,
      MUTED = 0xffb1b1ba;
  static final int F = MATCH_PARENT, W = WRAP_CONTENT;
  private Exchange wallet;
  private Context strings;
  private SharedPreferences prefs;
  private File cache;
  private final ExecutorService worker = Executors.newSingleThreadExecutor();
  private final Map<String, EditText> inputs = new LinkedHashMap<>();
  private final Map<String, Artwork> backgrounds = new HashMap<>();
  private final Map<String, LinearLayout> faces = new HashMap<>();
  private LinearLayout home, stack, trend, panel;
  private ScrollView scroll;
  private Dialog sheet;
  private String editing;
  private boolean dirty, rendering, busy, failed;
  private int status = R.string.bundled, page;
  private ConnectivityManager connectivity;
  private final ConnectivityManager.NetworkCallback network =
      new ConnectivityManager.NetworkCallback() {
        @Override
        public void onAvailable(Network n) {
          runOnUiThread(() -> refresh(false));
        }
      };

  @Override
  public void onCreate(Bundle state) {
    super.onCreate(state);
    prefs = getSharedPreferences("RateUmi", MODE_PRIVATE);
    cache = new File(getFilesDir(), "Rates.json");
    try {
      wallet =
          new Exchange(
              asset("Currencies.json"),
              asset("Rates.json"),
              prefs.getString("wallet", null),
              TimeZone.getDefault().getID(),
              Locale.getDefault());
    } catch (IOException | JSONException e) {
      throw new IllegalStateException(e);
    }
    try {
      Exchange.Table local =
          new Exchange.Table(
              new String(
                  Files.readAllBytes(cache.toPath()), java.nio.charset.StandardCharsets.UTF_8),
              wallet.currencies.keySet());
      if (!local.days.lastKey().isBefore(wallet.table.days.lastKey())) {
        wallet.table = local;
        status = R.string.cached;
      }
    } catch (IOException | JSONException ignored) {
    }
    localize();
    home = column();
    home.setBackgroundColor(INK);
    home.setFocusableInTouchMode(true);
    home.setOnApplyWindowInsetsListener(
        (v, insets) -> {
          int pad = Math.max(dp(18), (v.getWidth() - dp(600)) / 2);
          v.setPadding(
              pad + insets.getSystemWindowInsetLeft(),
              insets.getSystemWindowInsetTop(),
              pad + insets.getSystemWindowInsetRight(),
              insets.getSystemWindowInsetBottom());
          return insets;
        });
    setContentView(home);
    buildHome();
    connectivity = getSystemService(ConnectivityManager.class);
    connectivity.registerDefaultNetworkCallback(network);
  }

  @Override
  protected void onResume() {
    super.onResume();
    refresh(false);
  }

  @Override
  protected void onPause() {
    finishEntry();
    save();
    super.onPause();
  }

  @Override
  protected void onDestroy() {
    connectivity.unregisterNetworkCallback(network);
    worker.shutdownNow();
    super.onDestroy();
  }

  private void refresh(boolean force) {
    long age = System.currentTimeMillis() - prefs.getLong("checked", 0);
    if (busy
        || isDestroyed()
        || (!force && status != R.string.bundled && age >= 0 && age < 3600000)) return;
    busy = true;
    worker.execute(
        () -> {
          HttpURLConnection conn = null;
          try {
            String start = LocalDate.now(ZoneOffset.UTC).minusDays(100).toString();
            conn =
                (HttpURLConnection)
                    new URL("https://api.frankfurter.dev/v1/" + start + "..").openConnection();
            conn.setConnectTimeout(10000);
            conn.setReadTimeout(15000);
            if (conn.getResponseCode() != 200)
              throw new IOException("HTTP " + conn.getResponseCode());
            String data = read(conn.getInputStream());
            Exchange.Table next = new Exchange.Table(data, wallet.currencies.keySet());
            if (next.days.lastKey().isBefore(wallet.table.days.lastKey()))
              throw new IOException("Older rates");
            File temp = File.createTempFile("rates", ".tmp", getFilesDir());
            Files.write(temp.toPath(), data.getBytes(java.nio.charset.StandardCharsets.UTF_8));
            Files.move(
                temp.toPath(),
                cache.toPath(),
                java.nio.file.StandardCopyOption.ATOMIC_MOVE,
                java.nio.file.StandardCopyOption.REPLACE_EXISTING);
            runOnUiThread(() -> complete(next));
          } catch (Exception e) {
            runOnUiThread(() -> complete(null));
          } finally {
            if (conn != null) conn.disconnect();
          }
        });
  }

  private void complete(Exchange.Table next) {
    if (isDestroyed()) return;
    busy = false;
    failed = next == null;
    if (!failed) {
      wallet.table = next;
      status = R.string.synced;
      prefs.edit().putLong("checked", System.currentTimeMillis()).apply();
    }
    paint();
    if (page == R.string.settings) settings();
    if (page == R.string.trend) detail();
  }

  private String asset(String name) throws IOException {
    return read(getAssets().open(name));
  }

  private String read(InputStream input) throws IOException {
    try (BufferedReader in =
        new BufferedReader(new InputStreamReader(input, java.nio.charset.StandardCharsets.UTF_8))) {
      StringBuilder out = new StringBuilder();
      String line;
      while ((line = in.readLine()) != null) out.append(line);
      return out.toString();
    }
  }

  private void save() {
    prefs.edit().putString("wallet", wallet.save()).apply();
  }

  private void localize() {
    Configuration config = new Configuration(getResources().getConfiguration());
    config.setLocale(Locale.forLanguageTag(wallet.language));
    strings = createConfigurationContext(config);
  }

  private String t(int id) {
    return strings.getString(id);
  }

  private int dp(float n) {
    return Math.round(n * getResources().getDisplayMetrics().density);
  }

  private LinearLayout column() {
    LinearLayout l = new LinearLayout(this);
    l.setOrientation(LinearLayout.VERTICAL);
    return l;
  }

  private LinearLayout row() {
    LinearLayout l = new LinearLayout(this);
    l.setGravity(Gravity.CENTER_VERTICAL);
    return l;
  }

  private void gap(LinearLayout parent, int height) {
    parent.addView(new Space(this), 1, dp(height));
  }

  private void fill(LinearLayout parent, View v, int height) {
    parent.addView(v, new LinearLayout.LayoutParams(0, height, 1));
  }

  private void pad(View v, int x, int y) {
    v.setPadding(dp(x), dp(y), dp(x), dp(y));
  }

  private GradientDrawable round(int color, int radius) {
    GradientDrawable d = new GradientDrawable();
    d.setColor(color);
    d.setCornerRadius(dp(radius));
    return d;
  }

  private TextView text(String value, int size, int color, boolean bold) {
    TextView v = new TextView(this);
    v.setText(value);
    v.setTextColor(color);
    v.setTextSize(size);
    v.setGravity(Gravity.CENTER_VERTICAL);
    if (bold) v.setTypeface(Typeface.DEFAULT_BOLD);
    return v;
  }

  private TextView action(String label, boolean active, Runnable handler) {
    TextView v = text(label, 15, active ? INK : WHITE, true);
    v.setBackground(round(active ? ORANGE : PANEL, 15));
    pad(v, 10, 12);
    v.setMinHeight(dp(48));
    v.setGravity(Gravity.CENTER);
    v.setOnClickListener(b -> handler.run());
    return v;
  }

  private ImageButton icon(int image, int label, Runnable handler) {
    ImageButton v = new ImageButton(this);
    v.setImageResource(image);
    v.setContentDescription(t(label));
    v.setBackground(round(PANEL, 24));
    v.setColorFilter(WHITE);
    v.setOnClickListener(b -> handler.run());
    LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(dp(44), dp(44));
    params.leftMargin = dp(8);
    v.setLayoutParams(params);
    return v;
  }

  private void buildHome() {
    home.removeAllViews();
    LinearLayout header = row();
    Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    Path mark = new Path();
    View logo =
        new View(this) {
          @Override
          protected void onDraw(Canvas canvas) {

            p.setColor(ORANGE);
            canvas.scale(getWidth() / 36f, getWidth() / 36f);
            mark.reset();
            mark.moveTo(11, 4);
            mark.lineTo(36, 4);
            mark.lineTo(29, 13);
            mark.lineTo(4, 13);
            mark.close();
            canvas.drawPath(mark, p);
            canvas.translate(-4, 12);
            canvas.drawPath(mark, p);
          }
        };
    header.addView(logo, dp(36), dp(30));
    TextView title = text(getString(R.string.app_name), 31, WHITE, true);
    title.setLetterSpacing(-0.035f);
    title.setMaxLines(1);
    title.setAutoSizeTextTypeUniformWithConfiguration(15, 31, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
    pad(title, 10, 0);
    fill(header, title, W);
    header.addView(icon(R.drawable.history, R.string.history, this::history));
    header.addView(icon(R.drawable.settings, R.string.settings, this::showSettings));
    home.addView(header, F, dp(70));
    scroll = new ScrollView(this);
    scroll.setVerticalScrollBarEnabled(false);
    stack = column();
    scroll.addView(stack, F, W);
    home.addView(scroll, F, 0);
    ((LinearLayout.LayoutParams) scroll.getLayoutParams()).weight = 1;
    cards(wallet.base);
  }

  private void cards(String reveal) {
    finishEntry();
    stack.removeAllViews();
    inputs.clear();
    faces.clear();
    backgrounds.clear();
    for (String code : wallet.cards) {
      stack.addView(card(code), F, dp(wallet.cards.size() > 2 ? 148 : 176));
      gap(stack, 12);
    }
    if (wallet.cards.size() < wallet.currencies.size()) {
      TextView add = action("＋  " + t(R.string.add), false, () -> choose(null));
      add.setTextColor(ORANGE);
      stack.addView(add, F, dp(52));
    }
    trend = column();
    stack.addView(trend, F, W);
    paint();
    if (reveal != null && inputs.containsKey(reveal)) {
      View card = (View) faces.get(reveal).getParent();
      scroll.post(
          () -> {
            if (card.getBottom() > scroll.getScrollY() + scroll.getHeight())
              scroll.scrollTo(0, card.getBottom() - scroll.getHeight());
            else if (card.getTop() < scroll.getScrollY()) scroll.scrollTo(0, card.getTop());
          });
    }
    save();
  }

  private View card(String code) {
    Exchange.Unit unit = wallet.currencies.get(code);
    FrameLayout card = new FrameLayout(this);
    Artwork art = new Artwork(this, code, wallet.motion);
    backgrounds.put(code, art);
    card.addView(art, F, F);
    LinearLayout face = column();
    faces.put(code, face);
    pad(face, 18, 14);
    card.addView(face, F, F);
    LinearLayout tools = row();
    TextView choose = text(unit.flag() + "  " + code + " ﹀", 21, WHITE, true);
    choose.setOnClickListener(v -> choose(code));
    tools.addView(choose, W, dp(44));
    fill(tools, new Space(this), 1);
    if (wallet.cards.size() > 1)
      tools.addView(
          icon(
              R.drawable.remove,
              R.string.remove,
              () -> {
                finishEntry();
                wallet.remove(code);
                cards(null);
              }));
    tools.addView(
        icon(
            R.drawable.copy,
            R.string.copy,
            () -> {
              getSystemService(android.content.ClipboardManager.class)
                  .setPrimaryClip(
                      ClipData.newPlainText(code, wallet.display(code).replace(",", "")));
              if (android.os.Build.VERSION.SDK_INT < 33)
                Toast.makeText(this, t(R.string.copied), Toast.LENGTH_SHORT).show();
            }));
    face.addView(tools, F, W);
    LinearLayout amount = row();
    TextView symbol = text(unit.symbol() + " ", 30, WHITE, false);
    symbol.setAlpha(.72f);
    amount.addView(symbol);
    EditText edit = new EditText(this);
    inputs.put(code, edit);
    edit.setSingleLine(true);
    edit.setSelectAllOnFocus(true);
    edit.setBackground(null);
    pad(edit, 0, 0);
    edit.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
    edit.setContentDescription(code + " " + t(R.string.amount));
    edit.setHint("0");
    edit.setSaveEnabled(false);
    edit.setKeyListener(DigitsKeyListener.getInstance("0123456789., ０１２３４５６７８９．，"));
    edit.setRawInputType(
        android.text.InputType.TYPE_CLASS_NUMBER | android.text.InputType.TYPE_NUMBER_FLAG_DECIMAL);
    edit.setImeOptions(EditorInfo.IME_ACTION_DONE);
    edit.setOnEditorActionListener(
        (v, id, event) -> {
          finishEntry();
          return true;
        });
    edit.setOnFocusChangeListener(
        (v, focused) -> {
          if (focused) {
            wallet.activate(code);
            editing = code;
            rendering = true;
            edit.setText(wallet.display(code).replace(",", ""));
            edit.selectAll();
            rendering = false;
            paint();
            save();
          } else if (code.equals(editing)) endEdit();
        });
    edit.addTextChangedListener(
        new TextWatcher() {
          public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

          public void onTextChanged(CharSequence s, int start, int before, int count) {}

          public void afterTextChanged(Editable text) {
            if (rendering || !code.equals(editing)) return;
            String clean = Exchange.clean(text.toString());
            if (!clean.contentEquals(text)) {
              rendering = true;
              text.replace(0, text.length(), clean);
              rendering = false;
            }
            dirty = true;
            wallet.converted = false;
            wallet.amount = clean.isEmpty() ? BigDecimal.ZERO : new BigDecimal(clean);
            numbers();
          }
        });
    edit.addOnLayoutChangeListener(
        (v, l, t, r, b, ol, ot, or, ob) -> {
          if (r - l != or - ol) fit(edit);
        });
    fill(amount, edit, F);
    face.addView(amount, new LinearLayout.LayoutParams(F, 0, 1));
    card.setContentDescription(code + " · " + t(R.string.move));
    card.setAccessibilityDelegate(
        new View.AccessibilityDelegate() {
          @Override
          public void onInitializeAccessibilityNodeInfo(
              View host, android.view.accessibility.AccessibilityNodeInfo info) {
            super.onInitializeAccessibilityNodeInfo(host, info);
            int index = wallet.cards.indexOf(code);
            if (index > 0)
              info.addAction(
                  new android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction(
                      R.string.up, t(R.string.up)));
            if (index < wallet.cards.size() - 1)
              info.addAction(
                  new android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction(
                      R.string.down, t(R.string.down)));
          }

          @Override
          public boolean performAccessibilityAction(View host, int action, Bundle args) {
            if (action == R.string.up || action == R.string.down) {
              int index = wallet.cards.indexOf(code);
              int destination = index + (action == R.string.up ? -1 : 1);
              if (index < 0 || destination < 0 || destination >= wallet.cards.size()) return false;
              Collections.swap(wallet.cards, index, destination);
              cards(code);
              return true;
            }
            return super.performAccessibilityAction(host, action, args);
          }
        });
    card.setOnClickListener(
        v -> {
          finishEntry();
          wallet.activate(code);
          paint();
          save();
        });
    card.setOnLongClickListener(
        v -> {
          if (wallet.cards.size() < 2) return false;
          finishEntry();
          return v.startDragAndDrop(
              ClipData.newPlainText("currency", code), new View.DragShadowBuilder(v), code, 0);
        });
    card.setOnDragListener(
        (v, e) -> {
          if (!(e.getLocalState() instanceof String source) || !wallet.cards.contains(source))
            return false;
          switch (e.getAction()) {
            case DragEvent.ACTION_DRAG_ENTERED -> v.setAlpha(.68f);
            case DragEvent.ACTION_DRAG_EXITED, DragEvent.ACTION_DRAG_ENDED -> v.setAlpha(1);
            case DragEvent.ACTION_DROP -> {
              int index = wallet.cards.indexOf(code);
              wallet.cards.remove(source);
              wallet.cards.add(index, source);
              v.post(() -> cards(source));
            }
            case DragEvent.ACTION_DRAG_LOCATION -> {
              float y = v.getTop() + e.getY() - scroll.getScrollY();
              if (y < dp(50)) scroll.scrollBy(0, -dp(10));
              if (y > scroll.getHeight() - dp(50)) scroll.scrollBy(0, dp(10));
            }
          }
          return true;
        });
    return card;
  }

  private void fit(EditText edit) {
    float limit = dp(wallet.cards.size() > 2 ? 50 : 60);
    Paint measure = new Paint(edit.getPaint());
    measure.setTextSize(limit);
    float width = measure.measureText(edit.getText().toString()) + dp(3);
    float size =
        edit.getWidth() > 0
            ? Math.max(dp(13), limit * Math.min(1, edit.getWidth() / width))
            : limit;
    edit.setTextSize(android.util.TypedValue.COMPLEX_UNIT_PX, size);
  }

  private void numbers() {
    rendering = true;
    for (String code : wallet.cards) {
      EditText edit = inputs.get(code);
      if (!code.equals(editing)) edit.setText(wallet.display(code));
      fit(edit);
    }
    rendering = false;
  }

  private void paint() {
    numbers();
    for (String code : wallet.cards) {
      boolean active = code.equals(wallet.base);
      int color = active ? INK : WHITE;
      backgrounds.get(code).activate(active);
      LinearLayout face = faces.get(code);
      LinearLayout tools = (LinearLayout) face.getChildAt(0);
      ((TextView) tools.getChildAt(0)).setTextColor(color);
      for (int i = 2; i < tools.getChildCount(); i++) {
        ImageButton button = (ImageButton) tools.getChildAt(i);
        button.setColorFilter(color);
        button.setBackground(round(active ? 0x61fff3dc : 0x1fffffff, 24));
      }
      ((TextView) ((LinearLayout) face.getChildAt(1)).getChildAt(0)).setTextColor(color);
      inputs.get(code).setTextColor(color);
      inputs.get(code).setHintTextColor(color);
    }
    trend.removeAllViews();
    if (wallet.target != null) chart(trend, false);
  }

  private void endEdit() {
    if (dirty) wallet.record();
    dirty = false;
    editing = null;
    save();
    numbers();
  }

  private void finishEntry() {
    if (editing == null) return;
    getSystemService(InputMethodManager.class).hideSoftInputFromWindow(home.getWindowToken(), 0);
    home.requestFocus();
    if (editing != null) endEdit();
  }

  private void open(int id) {
    finishEntry();
    page = id;
    sheet = new Dialog(this, android.R.style.Theme_Material_NoActionBar);
    LinearLayout content = column();
    content.setBackgroundColor(INK);
    content.setOnApplyWindowInsetsListener(
        (v, insets) -> {
          int side = Math.max(dp(18), (v.getWidth() - dp(600)) / 2);
          v.setPadding(
              side + insets.getSystemWindowInsetLeft(),
              insets.getSystemWindowInsetTop(),
              side + insets.getSystemWindowInsetRight(),
              insets.getSystemWindowInsetBottom());
          return insets;
        });
    LinearLayout bar = row();
    fill(bar, text(t(id), 24, WHITE, true), W);
    bar.addView(icon(R.drawable.done, R.string.done, sheet::dismiss));
    content.addView(bar, F, dp(72));
    ScrollView view = new ScrollView(this);
    panel = column();
    view.addView(panel, F, W);
    content.addView(view, F, F);
    sheet.setContentView(content);
    sheet.setOnDismissListener(
        d -> {
          if (d == sheet) page = 0;
        });
    sheet.show();
  }

  private void choose(String old) {
    open(old == null ? R.string.add : R.string.choose);
    if (old != null && wallet.cards.size() > 1) {
      TextView remove =
          action(
              "−  " + t(R.string.remove) + " " + old,
              false,
              () -> {
                wallet.remove(old);
                sheet.dismiss();
                cards(null);
              });
      remove.setTextColor(ORANGE);
      panel.addView(remove, F, W);
      gap(panel, 10);
    }
    for (Exchange.Unit unit : wallet.currencies.values()) {
      String code = unit.code();
      if (wallet.cards.contains(code) && !code.equals(old)) continue;
      String name =
          wallet.language.equals("zh")
              ? unit.zh()
              : Currency.getInstance(code).getDisplayName(Locale.forLanguageTag(wallet.language));
      TextView v =
          action(
              unit.flag() + "   " + code + "     " + name,
              code.equals(old),
              () -> {
                wallet.set(code, old);
                sheet.dismiss();
                cards(code);
              });
      v.setGravity(Gravity.CENTER_VERTICAL);
      pad(v, 16, 16);
      panel.addView(v, F, W);
      gap(panel, 8);
    }
  }

  private void history() {
    open(R.string.history);
    if (wallet.records.isEmpty()) {
      panel.addView(text(t(R.string.empty), 17, MUTED, false));
      return;
    }
    for (String s : wallet.records) {
      TextView item = text(s, 17, WHITE, false);
      item.setTextIsSelectable(true);
      pad(item, 16, 16);
      item.setBackground(round(PANEL, 16));
      panel.addView(item, F, W);
      gap(panel, 10);
    }
    panel.addView(
        action(
            t(R.string.clear),
            true,
            () ->
                new AlertDialog.Builder(this)
                    .setTitle(t(R.string.clear))
                    .setNegativeButton(t(R.string.cancel), null)
                    .setPositiveButton(
                        t(R.string.clear),
                        (d, i) -> {
                          wallet.records.clear();
                          save();
                          sheet.dismiss();
                        })
                    .show()),
        F,
        W);
  }

  private void options(LinearLayout parent, String[] items, int selected, IntConsumer action) {
    LinearLayout group = row();
    for (int i = 0; i < items.length; i++) {
      int index = i;
      if (i > 0) group.addView(new Space(this), dp(8), 1);
      fill(group, action(items[i], selected == i, () -> action.accept(index)), W);
    }
    parent.addView(group, F, W);
    gap(parent, 18);
  }

  private void showSettings() {
    open(R.string.settings);
    settings();
  }

  private void settings() {
    panel.removeAllViews();
    panel.addView(text(t(R.string.places), 17, WHITE, true));
    gap(panel, 12);
    List<Integer> places = Arrays.asList(0, 2, 4, 6);
    options(
        panel,
        new String[] {"0", "2", "4", "6"},
        places.indexOf(wallet.places),
        i -> {
          wallet.places = places.get(i);
          save();
          paint();
          settings();
        });
    Switch motion = new Switch(this);
    motion.setText(t(R.string.motion));
    motion.setChecked(wallet.motion);
    motion.setOnCheckedChangeListener(
        (v, value) -> {
          wallet.motion = value;
          cards(null);
        });
    panel.addView(motion, F, dp(52));
    gap(panel, 14);
    panel.addView(text(t(R.string.language), 17, WHITE, true));
    gap(panel, 12);
    List<String> languages = Arrays.asList("zh", "ja", "en");
    options(
        panel,
        new String[] {"中文", "日本語", "English"},
        languages.indexOf(wallet.language),
        i -> {
          wallet.language = languages.get(i);
          save();
          localize();
          sheet.dismiss();
          buildHome();
          showSettings();
        });
    info();
  }

  private void info() {
    gap(panel, 16);
    TextView source =
        text(
            t(R.string.rates)
                + "\n"
                + wallet.table.days.lastKey()
                + " · "
                + t(status)
                + " · Frankfurter\n"
                + t(R.string.note)
                + (failed ? "\n" + t(R.string.failed) : ""),
            15,
            MUTED,
            false);
    source.setLineSpacing(dp(5), 1);
    panel.addView(source, F, W);
    gap(panel, 12);
    TextView button =
        action(
            t(R.string.refresh),
            false,
            () -> {
              refresh(true);
              if (page == R.string.trend) detail();
              else settings();
            });
    button.setEnabled(!busy);
    button.setTextColor(busy ? MUTED : ORANGE);
    panel.addView(button, F, W);
    gap(panel, 20);
  }

  private void detail() {
    panel.removeAllViews();
    chart(panel, true);
    info();
  }

  private String quote(Exchange.Point p) {
    return "1 " + wallet.base + " = " + p.price() + " " + wallet.target;
  }

  private String date(Exchange.Point p) {
    String fmt = wallet.language.equals("en") ? "MMM d" : "M月d日";
    return p.date()
        .format(DateTimeFormatter.ofPattern(fmt, Locale.forLanguageTag(wallet.language)));
  }

  private void chart(LinearLayout parent, boolean expanded) {
    gap(parent, 16);
    if (wallet.cards.size() > 2) {
      LinearLayout rail = row();
      rail.setContentDescription(t(R.string.compare));
      rail.addView(text(wallet.base + " →  ", 16, WHITE, true));
      HorizontalScrollView scroller = new HorizontalScrollView(this);
      scroller.setHorizontalScrollBarEnabled(false);
      LinearLayout choices = row();
      for (String code : wallet.cards)
        if (!code.equals(wallet.base)) {
          TextView chip =
              action(
                  wallet.currencies.get(code).flag() + " " + code,
                  code.equals(wallet.target),
                  () -> {
                    wallet.target = code;
                    save();
                    paint();
                    if (expanded) detail();
                  });
          choices.addView(chip, W, W);
          choices.addView(new Space(this), dp(7), 1);
          if (code.equals(wallet.target))
            scroller.post(
                () ->
                    scroller.scrollTo(
                        chip.getLeft() - (scroller.getWidth() - chip.getWidth()) / 2, 0));
        }
      scroller.addView(choices, W, W);
      fill(rail, scroller, W);
      parent.addView(rail, F, W);
      gap(parent, 14);
    }
    List<Exchange.Point> points = wallet.table.series(wallet.base, wallet.target, wallet.period);
    Exchange.Point first = points.get(0), last = points.get(points.size() - 1);
    double change = 100 * (last.value() / first.value() - 1);
    LinearLayout head = row();
    TextView pair =
        text(
            expanded ? wallet.base + " → " + wallet.target : quote(last),
            expanded ? 21 : 17,
            WHITE,
            true);
    pair.setAutoSizeTextTypeUniformWithConfiguration(
        11, expanded ? 21 : 17, 1, android.util.TypedValue.COMPLEX_UNIT_SP);
    pair.setMaxLines(1);
    fill(head, pair, dp(38));
    head.addView(
        text(
            wallet.period
                + t(R.string.days)
                + String.format(Locale.US, "  %+.2f%%", change)
                + (expanded ? "" : "  ›"),
            14,
            change < 0 ? 0xffff7676 : 0xff62ddb2,
            true));
    parent.addView(head, F, W);
    TextView cursor = text("", 15, MUTED, false),
        rate = text("", 23, WHITE, true),
        equivalent = text("", 16, MUTED, false);
    IntConsumer select =
        i -> {
          Exchange.Point point = points.get(i);
          cursor.setText(point.date().toString());
          rate.setText(quote(point));
          equivalent.setText(
              wallet.display(wallet.base)
                  + " "
                  + wallet.base
                  + " → "
                  + Exchange.format(wallet.amount.multiply(point.rate()), wallet.places)
                  + " "
                  + wallet.target);
        };
    if (expanded) {
      gap(parent, 10);
      parent.addView(cursor);
      gap(parent, 6);
      parent.addView(rate);
      parent.addView(equivalent);
      select.accept(points.size() - 1);
    }
    Graph graph = new Graph(this, points, expanded ? select : null);
    graph.setContentDescription(t(R.string.trend) + " " + quote(last));
    parent.addView(graph, F, dp(expanded ? 210 : 86));
    LinearLayout dates = row();
    fill(dates, text(date(first), 13, MUTED, false), W);
    dates.addView(text(date(last), 13, MUTED, false));
    parent.addView(dates, F, W);
    gap(parent, 14);
    if (!expanded) {
      View.OnClickListener click =
          v -> {
            open(R.string.trend);
            detail();
          };
      graph.setOnClickListener(click);
      head.setOnClickListener(click);
      dates.setOnClickListener(click);
      parent.addView(text(last.date() + " · " + t(status), 13, MUTED, false));
      gap(parent, 18);
      return;
    }
    List<Integer> periods = Arrays.asList(7, 30, 90);
    String days = t(R.string.days);
    options(
        parent,
        new String[] {"7" + days, "30" + days, "90" + days},
        periods.indexOf(wallet.period),
        i -> {
          wallet.period = periods.get(i);
          save();
          paint();
          detail();
        });
    Comparator<Exchange.Point> order = Comparator.comparing(Exchange.Point::rate);
    LinearLayout stats = row();
    for (Exchange.Point p :
        Arrays.asList(Collections.min(points, order), Collections.max(points, order))) {
      boolean low = stats.getChildCount() == 0;
      if (!low) stats.addView(new Space(this), dp(10), 1);
      fill(
          stats,
          action(
              t(low ? R.string.low : R.string.high) + " · " + date(p) + "\n" + p.price(),
              false,
              () -> graph.select(points.indexOf(p))),
          W);
    }
    parent.addView(stats, F, W);
  }
}
