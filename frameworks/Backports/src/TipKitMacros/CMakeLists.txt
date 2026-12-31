cmake_minimum_required(VERSION 3.22)
project(TipKitMacros LANGUAGES Swift)

find_package(SwiftSyntax CONFIG REQUIRED)

add_executable(TipKitMacros
  Plugin.swift
  Parameter.swift)
set_target_properties(TipKitMacros PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_link_libraries(TipKitMacros PRIVATE
  SwiftSyntax::SwiftSyntax
  SwiftSyntax::SwiftSyntaxBuilder
  SwiftSyntax::SwiftSyntaxMacros
  SwiftSyntax::SwiftCompilerPlugin)

install(TARGETS TipKitMacros RUNTIME DESTINATION bin)
