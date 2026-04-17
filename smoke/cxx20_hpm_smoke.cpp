#include <compare>
#include <concepts>
#include <numbers>
#include <span>
#include <type_traits>

constinit int g_magic = 7;

template <typename T>
concept FloatLike = std::is_floating_point_v<T>;

FloatLike auto sum_with_pi(std::span<const float> xs) {
  float total = 0.0f;
  for (float v : xs) {
    total += v;
  }
  return total + std::numbers::pi_v<float>;
}

static_assert(std::same_as<decltype(1 <=> 2), std::strong_ordering>);

int main() {
  float data[2] = {1.0f, 2.0f};
  auto result = sum_with_pi(std::span<const float>(data, 2));
  return result > 0.0f ? g_magic : 0;
}
