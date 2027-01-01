cmake_minimum_required(VERSION 3.22)
project(SwiftDataMacros LANGUAGES Swift)

find_package(SwiftSyntax CONFIG REQUIRED)

add_executable(SwiftDataMacros
  Plugin.swift
  Model.swift
  ModelActor.swift
  Properties.swift
  Constraints.swift
  Support.swift)
set_target_properties(SwiftDataMacros PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
target_link_libraries(SwiftDataMacros PRIVATE
  SwiftSyntax::SwiftSyntax
  SwiftSyntax::SwiftSyntaxBuilder
  SwiftSyntax::SwiftSyntaxMacros
  SwiftSyntax::SwiftCompilerPlugin)

install(TARGETS SwiftDataMacros RUNTIME DESTINATION bin)
