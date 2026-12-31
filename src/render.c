#include <stdbool.h>
#include <stdint.h>

#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default"), used))
#endif

// The Dart decoder expands the packed coefficients into four zero-padded
// squares in LPQA order. See format.dart and
// https://evanw.github.io/thumbhash/.
enum { LUMA = 7, CHROMA = 3, ALPHA = 5 };

// Collapse the vertical terms once per scanline. A rectangular luma triangle
// always fits inside the 7x7 triangle. The other coefficients are zero.
static inline void collapse(const double *weights, const double *vertical,
                            int height, int bands, double *row) {
  for (int u = 0; u < bands; u++) {
    double sum = weights[u];
    for (int v = 1; v < bands - u; v++) {
      sum += weights[v * bands + u] * vertical[v * height];
    }
    row[u] = sum;
  }
}

static inline double sample(const double *row, const double *horizontal,
                            int width, int bands) {
  double sum = row[0];
  for (int u = 1; u < bands; u++) {
    sum += row[u] * horizontal[u * width];
  }
  return sum;
}

static inline uint8_t to_byte(double value) {
  return value <= 0 ? 0 : value >= 1 ? 255 : (uint8_t)(value * 255);
}

static inline uint8_t multiply(uint8_t channel, uint8_t alpha) {
  return (channel * alpha + 127) / 255;
}

// Dart owns the memory and validates the dimensions (1..32) before calling.
// The basis tables have 7 rows of width and height doubles respectively.
EXPORT void thumbhash_fast_render(const double *weights,
                                  const double *horizontal,
                                  const double *vertical, uint8_t *rgba,
                                  int32_t width, int32_t height, bool has_alpha,
                                  bool premultiply_alpha) {
  const double *p = weights + LUMA * LUMA;
  const double *q = p + CHROMA * CHROMA;
  const double *a = q + CHROMA * CHROMA;
  for (int y = 0; y < height; y++) {
    double l_row[LUMA], p_row[CHROMA], q_row[CHROMA], a_row[ALPHA];
    collapse(weights, vertical + y, height, LUMA, l_row);
    collapse(p, vertical + y, height, CHROMA, p_row);
    collapse(q, vertical + y, height, CHROMA, q_row);
    if (has_alpha) {
      collapse(a, vertical + y, height, ALPHA, a_row);
    }

    for (int x = 0; x < width; x++, rgba += 4) {
      const double *basis = horizontal + x;
      const double luma = sample(l_row, basis, width, LUMA);
      const double yellow = sample(p_row, basis, width, CHROMA);
      const double red_green = sample(q_row, basis, width, CHROMA);
      const uint8_t alpha =
          has_alpha ? to_byte(sample(a_row, basis, width, ALPHA)) : 255;
      const double blue = luma - (2.0 / 3.0) * yellow;
      const double red = (3 * luma - blue + red_green) * 0.5;
      const uint8_t multiplier = premultiply_alpha ? alpha : 255;
      rgba[0] = multiply(to_byte(red), multiplier);
      rgba[1] = multiply(to_byte(red - red_green), multiplier);
      rgba[2] = multiply(to_byte(blue), multiplier);
      rgba[3] = alpha;
    }
  }
}
