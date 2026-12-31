#include "number.h"
#include <charconv>
#include <string>

const char *revenant_probe_number(double value)
{
    static std::string text;
    char digits[64];
    std::to_chars_result end = std::to_chars(digits, digits + sizeof digits, value);
    text.assign(digits, end.ptr);
    return text.c_str();
}
