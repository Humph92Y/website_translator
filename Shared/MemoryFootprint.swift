import Darwin

/// 현재 프로세스의 실제 메모리 사용량(phys_footprint, MB).
/// Broadcast Extension은 약 50 MB를 넘으면 시스템이 강제 종료하는 것으로 개발자 포럼에 보고되어 있어
/// (Apple 공식 문서에는 수치 없음) PoC 단계에서 계속 측정합니다.
enum MemoryFootprint {
    static func currentMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / 1_048_576
    }
}
