cmake_minimum_required(VERSION 3.22)
project(SwiftDataMacros LANGUAGES Swift)

find_package(SwiftSyntax CONFIG REQUIRED)

set(SWIFT_SYNTAX_SOURCE "" CACHE PATH "The swift-syntax source tree, whose CompilerPlugin protocol is the plugin's entry point")
set(COMPILER_PLUGIN_SOURCE "${SWIFT_SYNTAX_SOURCE}/Sources/SwiftCompilerPlugin/CompilerPlugin.swift")
if(NOT EXISTS "${COMPILER_PLUGIN_SOURCE}")
  message(FATAL_ERROR "SWIFT_SYNTAX_SOURCE names no CompilerPlugin.swift: ${COMPILER_PLUGIN_SOURCE}")
endif()

add_executable(SwiftDataMacros
  Plugin.swift
  Model.swift
  ModelActor.swift
  Properties.swift
  Constraints.swift
  Support.swift
  "${COMPILER_PLUGIN_SOURCE}")
set_target_properties(SwiftDataMacros PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_link_libraries(SwiftDataMacros PRIVATE
  SwiftSyntax::SwiftSyntax
  SwiftSyntax::SwiftSyntaxBuilder
  SwiftSyntax::SwiftSyntaxMacros
  SwiftSyntax::SwiftCompilerPluginMessageHandling)

install(TARGETS SwiftDataMacros RUNTIME DESTINATION bin)
