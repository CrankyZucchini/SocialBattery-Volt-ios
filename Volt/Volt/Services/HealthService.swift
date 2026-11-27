import HealthKit

final class HealthService: ObservableObject {
    @Published private(set) var isGranted: Bool = false
    @Published private(set) var latestHRV: Double? = nil
    @Published private(set) var latestHRVDate: Date? = nil

    private let healthStore = HKHealthStore()

    func requestAccess() {
        guard HKHealthStore.isHealthDataAvailable(),
              let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN)
        else { return }

        healthStore.requestAuthorization(toShare: nil, read: [hrvType]) { [weak self] success, _ in
            DispatchQueue.main.async {
                self?.isGranted = success
                if success { self?.fetchLatestHRV() }
            }
        }
    }

    func fetchLatestHRV() {
        guard let hrvType = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return }
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
        let query = HKSampleQuery(sampleType: hrvType, predicate: nil, limit: 1, sortDescriptors: [sort]) {
            [weak self] _, samples, _ in
            guard let sample = samples?.first as? HKQuantitySample else { return }
            let value = sample.quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))
            DispatchQueue.main.async {
                self?.latestHRV = value
                self?.latestHRVDate = Date()
            }
        }
        healthStore.execute(query)
    }
}
