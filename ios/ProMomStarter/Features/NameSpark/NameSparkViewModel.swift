import Foundation

@MainActor
protocol NameSparkViewModelDelegate: AnyObject {
    func nameSparkViewModelDidUpdate(_ viewModel: NameSparkViewModel)
}

@MainActor
final class NameSparkViewModel {
    struct State {
        var selectedGender: NameGender?
        var selectedOrigins: Set<NameOrigin> = []
        var startingLetter = ""
        var isLoading = false
        var hasPerformedSearch = false
        var results: [NameSearchResult] = []
        var errorMessage: String?
        var showSavedOnly = false
    }

    weak var delegate: NameSparkViewModelDelegate?
    private(set) var state = State()

    #if DEBUG
    var stateForTesting: State {
        get { state }
        set { state = newValue }
    }
    #endif

    private let apiClient: NameSparkAPIClientProtocol
    private var searchTask: Task<Void, Never>?

    init(apiClient: NameSparkAPIClientProtocol) {
        self.apiClient = apiClient
    }

    deinit {
        searchTask?.cancel()
    }

    func viewDidLoad() {
        delegate?.nameSparkViewModelDidUpdate(self)
    }

    var isFindButtonEnabled: Bool {
        state.selectedGender != nil || !state.selectedOrigins.isEmpty || !state.startingLetter.isEmpty
    }

    var savedResultsCount: Int {
        state.results.filter { $0.isFavorite }.count
    }

    var displayedResults: [NameSearchResult] {
        state.showSavedOnly
            ? state.results.filter { $0.isFavorite }
            : state.results
    }

    func setShowSavedOnly(_ isOn: Bool) {
        guard state.showSavedOnly != isOn else { return }
        state.showSavedOnly = isOn
        delegate?.nameSparkViewModelDidUpdate(self)
    }

    func setGender(at index: Int) {
        switch index {
        case 1:
            state.selectedGender = .girl
        case 2:
            state.selectedGender = .boy
        case 3:
            state.selectedGender = .unisex
        default:
            state.selectedGender = nil
        }

        delegate?.nameSparkViewModelDidUpdate(self)
    }

    func toggleOrigin(_ origin: NameOrigin) {
        if state.selectedOrigins.contains(origin) {
            state.selectedOrigins.remove(origin)
        } else {
            state.selectedOrigins.insert(origin)
        }

        delegate?.nameSparkViewModelDidUpdate(self)
    }

    func updateStartingLetter(_ rawValue: String) {
        let trimmed = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
        state.startingLetter = String(trimmed.prefix(1))

        delegate?.nameSparkViewModelDidUpdate(self)
    }

    func result(at indexPath: IndexPath) -> NameSearchResult? {
        let list = displayedResults
        guard list.indices.contains(indexPath.row) else { return nil }
        return list[indexPath.row]
    }

    func findNames() {
        searchTask?.cancel()

        let request = buildRequest()
        state.isLoading = true
        state.errorMessage = nil
        delegate?.nameSparkViewModelDidUpdate(self)

        searchTask = Task { [weak self] in
            guard let self else { return }

            do {
                let results = try await self.apiClient.search(request: request)
                try Task.checkCancellation()

                self.state.isLoading = false
                self.state.hasPerformedSearch = true
                self.state.results = results
                self.state.errorMessage = nil
                self.delegate?.nameSparkViewModelDidUpdate(self)
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled {
                    return
                }
                self.state.isLoading = false
                self.state.hasPerformedSearch = true
                self.state.results = []
                self.state.errorMessage = Self.presentableErrorMessage(from: error)
                self.delegate?.nameSparkViewModelDidUpdate(self)
            }
        }
    }

    func applyFavoriteUpdate(_ detail: NameDetail) {
        guard let index = state.results.firstIndex(where: { $0.id == detail.id }) else {
            return
        }

        let existing = state.results[index]
        state.results[index] = NameSearchResult(
            id: existing.id,
            name: existing.name,
            meaning: existing.meaning,
            gender: existing.gender,
            origin: existing.origin,
            matchScore: existing.matchScore,
            isFavorite: detail.isFavorite
        )

        delegate?.nameSparkViewModelDidUpdate(self)
    }

    private func buildRequest() -> NameSparkSearchRequest {
        let sortedOrigins = state.selectedOrigins
            .sorted { $0.rawValue < $1.rawValue }

        let letter = state.startingLetter.isEmpty ? nil : state.startingLetter

        return NameSparkSearchRequest(
            gender: state.selectedGender,
            origins: sortedOrigins,
            startingLetter: letter,
            limit: nil
        )
    }

    private static func presentableErrorMessage(from error: Error) -> String {
        if let httpError = error as? HTTPClientError {
            return httpError.errorDescription ?? "Search failed. Please try again."
        }
        return "Search failed. Please try again."
    }
}
