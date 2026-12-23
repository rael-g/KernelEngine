cmake_minimum_required(VERSION 3.21)
project(c_pong C)

find_package(Karnix REQUIRED CONFIG)

add_executable(c_pong main.c pong.c)
set_target_properties(c_pong PROPERTIES C_STANDARD 11 C_STANDARD_REQUIRED ON)
target_link_libraries(c_pong PRIVATE
    Karnix::ke_sdk
    Karnix::ke_sdk_defaults
    Karnix::ke_composition_templates)
if(NOT WIN32)
    target_link_libraries(c_pong PRIVATE m)
endif()
