cmake_minimum_required(VERSION 3.22)
project(AppIntentsMacros LANGUAGES Swift)

find_package(SwiftSyntax CONFIG REQUIRED)

add_executable(AppIntentsMacros
  Plugin.swift
  Properties.swift)
set_target_properties(AppIntentsMacros PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_link_libraries(AppIntentsMacros PRIVATE
  SwiftSyntax::SwiftSyntax
  SwiftSyntax::SwiftSyntaxBuilder
  SwiftSyntax::SwiftSyntaxMacros
  SwiftSyntax::SwiftCompilerPlugin)

install(TARGETS AppIntentsMacros RUNTIME DESTINATION bin)
