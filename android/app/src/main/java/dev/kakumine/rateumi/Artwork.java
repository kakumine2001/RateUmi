package dev.kakumine.rateumi;

import static dev.kakumine.rateumi.MainActivity.*;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.*;
import android.graphics.drawable.Drawable;
import android.os.SystemClock;
import android.view.*;
import java.util.List;
import java.util.function.IntConsumer;

final class Artwork extends View {
  private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
  private final Path plane = new Path();
  private final Drawable dots;
  private final boolean motion;
  private boolean active;
  private Shader gradient;

  Artwork(Context context, String code, boolean motion) {
    super(context);
    this.motion = motion;
    int landmark =
        switch (code) {
          case "USD" -> R.drawable.c_usd;
          case "CNY" -> R.drawable.c_cny;
          case "EUR" -> R.drawable.c_eur;
          case "JPY" -> R.drawable.c_jpy;
          case "HKD" -> R.drawable.c_hkd;
          case "GBP" -> R.drawable.c_gbp;
          case "KRW" -> R.drawable.c_krw;
          case "AUD" -> R.drawable.c_aud;
          case "CAD" -> R.drawable.c_cad;
          case "SGD" -> R.drawable.c_sgd;
          case "THB" -> R.drawable.c_thb;
          case "NZD" -> R.drawable.c_nzd;
          case "CHF" -> R.drawable.c_chf;
          case "MYR" -> R.drawable.c_myr;
          case "PHP" -> R.drawable.c_php;
          case "INR" -> R.drawable.c_inr;
          case "IDR" -> R.drawable.c_idr;
          case "DKK" -> R.drawable.c_dkk;
          case "SEK" -> R.drawable.c_sek;
          case "NOK" -> R.drawable.c_nok;
          case "MXN" -> R.drawable.c_mxn;
          case "BRL" -> R.drawable.c_brl;
          case "TRY" -> R.drawable.c_try;
          case "ZAR" -> R.drawable.c_zar;
          default -> throw new IllegalArgumentException(code);
        };
    dots = context.getDrawable(landmark).mutate();
    dots.setBounds(19, 35, 165, 147);
    float[] vertices = {
      -12, -5, -9, -5, -6, -2, 0, -2, -5, -10, -2, -10, 6, -2, 12, -2, 14, 0, 12, 2, 6, 2, -2, 10,
      -5, 10, 0, 2, -6, 2, -9, 5, -12, 5, -10, 0
    };
    plane.moveTo(vertices[0], vertices[1]);
    for (int i = 2; i < vertices.length; i += 2) plane.lineTo(vertices[i], vertices[i + 1]);
    plane.close();
  }

  void activate(boolean value) {
    active = value;
    dots.setTint(active ? 0x8049210a : 0x42ffffff);
    invalidate();
  }

  @Override
  protected void onSizeChanged(int w, int h, int ow, int oh) {
    if (w == 0 && h == 0) return;
    gradient = new LinearGradient(0, 0, w, h, 0xffff902f, 0xffff6516, Shader.TileMode.CLAMP);
  }

  @Override
  protected void onDraw(Canvas c) {
    float scale = getHeight() / 150f;
    paint.setStyle(Paint.Style.FILL);
    paint.setColor(PANEL);
    paint.setShader(active ? gradient : null);
    c.drawRoundRect(0, 0, getWidth(), getHeight(), 23 * scale, 23 * scale, paint);
    paint.setShader(null);
    c.save();
    c.translate(getWidth() - 174 * scale, 0);
    c.scale(scale, scale);
    paint.setColor(0x0cffffff);
    c.drawCircle(104, 82, 75, paint);
    dots.draw(c);
    if (active) {
      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(1.2f);
      paint.setColor(0xcaffffff);
      c.save();
      c.rotate(-35, 99, 82);
      c.drawOval(-9, 52, 207, 112, paint);
      c.restore();
      boolean animate = motion && ValueAnimator.areAnimatorsEnabled() && isShown();
      float p = animate ? (SystemClock.uptimeMillis() % 7000) / 7000f : 0.35f;
      c.translate(13 + 30 * p + 72 * p * p, 135 - 88 * p - 4 * p * p);
      c.rotate(-60 + 30 * p);
      paint.setStyle(Paint.Style.FILL);
      paint.setColor(INK);
      paint.setAlpha((int) (255 * Math.min(1, Math.min(7 * p, 5 * (1 - p)))));
      c.drawPath(plane, paint);
      if (animate) postInvalidateDelayed(33);
    }
    c.restore();
  }
}

final class Graph extends View {
  final List<Exchange.Point> points;
  final IntConsumer onPoint;
  final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
  final Path path = new Path();
  final float density = getResources().getDisplayMetrics().density;
  final double low, high;
  private final DashPathEffect dash = new DashPathEffect(new float[] {3 * density, 5 * density}, 0);
  private LinearGradient shading;

  @Override
  protected void onSizeChanged(int w, int h, int oldWidth, int oldHeight) {
    shading =
        new LinearGradient(0, 0, 0, Math.max(h, 1), 0x53ff731b, 0x00ff731b, Shader.TileMode.CLAMP);
  }

  int selected;

  Graph(Context context, List<Exchange.Point> series, IntConsumer callback) {
    super(context);
    points = series;
    onPoint = callback;
    selected = points.size() - 1;
    low = points.stream().mapToDouble(Exchange.Point::value).min().getAsDouble();
    high = points.stream().mapToDouble(Exchange.Point::value).max().getAsDouble();
  }

  float x(int i) {
    long start = points.get(0).date().toEpochDay();
    long span = points.get(points.size() - 1).date().toEpochDay() - start;
    return 6 * density
        + (getWidth() - 12 * density)
            * (points.get(i).date().toEpochDay() - start)
            / Math.max(1, span);
  }

  float y(int i) {
    if (low == high) return getHeight() / 2f;
    return 9 * density
        + (getHeight() - 18 * density) * (float) ((high - points.get(i).value()) / (high - low));
  }

  void select(int i) {
    selected = i;
    onPoint.accept(i);
    invalidate();
  }

  @Override
  public boolean onTouchEvent(MotionEvent e) {
    if (onPoint == null) return super.onTouchEvent(e);
    int action = e.getActionMasked();
    if (action == MotionEvent.ACTION_DOWN) getParent().requestDisallowInterceptTouchEvent(true);
    if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE) {
      int best = 0;
      for (int i = 1; i < points.size(); i++)
        if (Math.abs(x(i) - e.getX()) < Math.abs(x(best) - e.getX())) best = i;
      select(best);
    }
    if (action == MotionEvent.ACTION_UP) performClick();
    return true;
  }

  @Override
  public boolean performClick() {
    super.performClick();
    return true;
  }

  @Override
  protected void onDraw(Canvas c) {
    path.reset();
    path.moveTo(x(0), y(0));
    for (int i = 1; i < points.size(); i++) path.lineTo(x(i), y(i));
    paint.setStyle(Paint.Style.STROKE);
    paint.setStrokeWidth(density);
    paint.setPathEffect(dash);
    paint.setColor(0x56ffffff);
    c.drawLine(0, y(0), getWidth(), y(0), paint);
    if (onPoint != null) c.drawLine(x(selected), 0, x(selected), getHeight(), paint);
    paint.setPathEffect(null);
    paint.setColor(ORANGE);
    paint.setStrokeWidth(2.4f * density);
    paint.setStrokeJoin(Paint.Join.ROUND);
    c.drawPath(path, paint);
    paint.setStyle(Paint.Style.FILL);
    c.drawCircle(x(selected), y(selected), 4.5f * density, paint);
    path.lineTo(x(points.size() - 1), getHeight());
    path.lineTo(x(0), getHeight());
    path.close();
    paint.setShader(shading);
    c.drawPath(path, paint);
    paint.setShader(null);
  }
}
