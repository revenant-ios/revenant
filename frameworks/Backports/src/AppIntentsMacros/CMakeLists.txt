cmake_minimum_required(VERSION 3.22)
project(AppIntentsMacros LANGUAGES Swift)

find_package(SwiftSyntax CONFIG REQUIRED)

set(SWIFT_SYNTAX_SOURCE "" CACHE PATH "The swift-syntax source tree, whose CompilerPlugin protocol is the plugin's entry point")
set(COMPILER_PLUGIN_SOURCE "${SWIFT_SYNTAX_SOURCE}/Sources/SwiftCompilerPlugin/CompilerPlugin.swift")
if(NOT EXISTS "${COMPILER_PLUGIN_SOURCE}")
  message(FATAL_ERROR "SWIFT_SYNTAX_SOURCE names no CompilerPlugin.swift: ${COMPILER_PLUGIN_SOURCE}")
endif()

add_executable(AppIntentsMacros
  Plugin.swift
  Properties.swift
  "${COMPILER_PLUGIN_SOURCE}")
set_target_properties(AppIntentsMacros PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_link_libraries(AppIntentsMacros PRIVATE
  SwiftSyntax::SwiftSyntax
  SwiftSyntax::SwiftSyntaxBuilder
  SwiftSyntax::SwiftSyntaxMacros
  SwiftSyntax::SwiftCompilerPluginMessageHandling)

install(TARGETS AppIntentsMacros RUNTIME DESTINATION bin)
