# SPDX-License-Identifier: MIT
# Copyright (c) 2026 EoS Project
#
# `efwtool pack` must exit non-zero when the image cannot be written, whether
# the failure surfaces in fwrite() or only when fclose() flushes stdio's
# buffer. A file-size limit of 0 (`ulimit -f 0`, with SIGXFSZ ignored so the
# write fails with EFBIG instead of killing the process) makes every write to
# the output file fail.
#   cmake -DEFWTOOL=<exe> -DSH=<posix sh> -DWORKDIR=<dir> -P efwtool_write_failure.cmake
#
# small: header + payload fit in stdio's buffer, so fwrite() succeeds and the
#        error appears only at fclose(). This is the case that used to exit 0.
# large: the payload is bigger than any stdio buffer, so fwrite() itself fails.

set(_small "${WORKDIR}/efwtool_write_failure_small.bin")
set(_large "${WORKDIR}/efwtool_write_failure_large.bin")
set(_image "${WORKDIR}/efwtool_write_failure.img")

file(WRITE "${_small}" "eFirmware write-failure test payload\n")
string(REPEAT "w" 1024 _kib)
string(REPEAT "${_kib}" 256 _large_data)
file(WRITE "${_large}" "${_large_data}")

set(_failed "")
foreach(_case small large)
    if(_case STREQUAL "small")
        set(_payload "${_small}")
    else()
        set(_payload "${_large}")
    endif()
    file(REMOVE "${_image}")
    execute_process(
        COMMAND "${SH}" -c "trap '' XFSZ; ulimit -f 0; exec \"$0\" pack \"$1\" \"$2\""
                "${EFWTOOL}" "${_payload}" "${_image}"
        RESULT_VARIABLE rc OUTPUT_VARIABLE out ERROR_VARIABLE err)
    message(STATUS "${_case}: exit ${rc}\n${out}${err}")
    # The image must exist: an fopen() failure (unwritable WORKDIR) also exits
    # 1 with "cannot write", and must not pass for a write failure.
    if(NOT rc EQUAL 1)
        string(APPEND _failed " ${_case}(exit ${rc}, expected 1)")
    elseif(NOT EXISTS "${_image}")
        string(APPEND _failed " ${_case}(output never opened; not a write failure)")
    elseif(_case STREQUAL "small" AND NOT err MATCHES "efwtool: cannot write .*: File too large")
        # Only fclose() reports this case; anything else means the buffered
        # path this test exists for was not exercised.
        string(APPEND _failed " ${_case}(no fclose() error on stderr)")
    elseif(NOT err MATCHES "efwtool: (cannot write|short write on) ")
        string(APPEND _failed " ${_case}(no write error on stderr)")
    elseif(out MATCHES "packed")
        string(APPEND _failed " ${_case}(reported 'packed')")
    endif()
endforeach()

file(REMOVE "${_small}" "${_large}" "${_image}")
if(_failed)
    message(FATAL_ERROR "efwtool pack hid a write failure:${_failed}")
endif()
