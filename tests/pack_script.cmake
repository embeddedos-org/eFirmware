# SPDX-License-Identifier: MIT
# Copyright (c) 2026 EoS Project
#
# Runs a board pack script and checks the addresses in the images it writes.
#   cmake -DSH=<sh> -DSCRIPT=<pack-*.sh> -DEFWTOOL=<exe> -DPAYLOAD=<file>
#         -DOUT=<image> -DBOARD=stm32f4|esp32s3 -P pack_script.cmake
# --load without --entry must move the entry point with the load address:
# eBoot refuses an image whose entry point lies outside it.

set(ENV{EFWTOOL} "${EFWTOOL}")

function(run)
    file(REMOVE "${OUT}")
    execute_process(COMMAND "${SH}" "${SCRIPT}" "${PAYLOAD}" "${OUT}" ${ARGN}
                    RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
    set(rc "${rc}" PARENT_SCOPE)
    set(err "${err}" PARENT_SCOPE)
endfunction()

function(expect_addresses load entry)
    run(${ARGN})
    if(NOT rc EQUAL 0)
        message(FATAL_ERROR "'${ARGN}': exit ${rc}, expected 0\n${err}")
    endif()
    execute_process(COMMAND "${EFWTOOL}" inspect "${OUT}" OUTPUT_VARIABLE out)
    foreach(_want "load_addr +${load}" "entry_addr +${entry}")
        if(NOT out MATCHES "(^|\n)${_want}\r?\n")
            message(FATAL_ERROR "'${ARGN}': header lacks '${_want}':\n${out}")
        endif()
    endforeach()
endfunction()

if(BOARD STREQUAL "stm32f4")
    expect_addresses(0x08010000 0x08010100)
    expect_addresses(0x08020000 0x08020100 --load 0x08020000)
    expect_addresses(0x08020000 0x08020100 --load 134348800)
    expect_addresses(0x08020000 0x08020200 --load 0x08020000 --entry 0x08020200)
    expect_addresses(0x08020000 0x08020200 --entry 0x08020200 --load 0x08020000)
elseif(BOARD STREQUAL "esp32s3")
    expect_addresses(0x00010000 0x00010000)
    expect_addresses(0x00110000 0x00110000 --load 0x110000)
    expect_addresses(0x00110000 0x00110020 --load 0x110000 --entry 0x110020)
    expect_addresses(0x00110000 0x00110020 --entry 0x110020 --load 0x110000)
else()
    message(FATAL_ERROR "BOARD must be stm32f4 or esp32s3")
endif()

# A malformed --load still gets efwtool's own message.
foreach(_bad 0x0801000G 08 0x abc)
    run(--load ${_bad})
    if(NOT rc EQUAL 2 OR NOT err MATCHES "bad --load '${_bad}'")
        message(FATAL_ERROR "--load ${_bad}: exit ${rc}, expected 2\n${err}")
    endif()
endforeach()
file(REMOVE "${OUT}")
