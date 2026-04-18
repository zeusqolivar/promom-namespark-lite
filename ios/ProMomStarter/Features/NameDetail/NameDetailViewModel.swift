import Foundation

@MainActor
protocol NameDetailViewModelDelegate: AnyObject {
    func nameDetailViewModelDidUpdate(_ viewModel: NameDetailViewModel)
}

@MainActor
final class NameDetailViewModel {
    struct State {
        var isLoading = false
        var isSaving = false
        var detail: NameDetail?
        var errorMessage: String?
    }

    weak var delegate: NameDetailViewModelDelegate?
    var onFavoriteUpdated: ((NameDetail) -> Void)?
    private(set) var state = State()

    let seedName: String

    private let nameID: String
    private let apiClient: NameSparkAPIClientProtocol
    private var loadTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?

    init(nameID: String, seedName: String, apiClient: NameSparkAPIClientProtocol) {
        self.nameID = nameID
        self.seedName = seedName
        self.apiClient = apiClient
    }

    deinit {
        loadTask?.cancel()
        saveTask?.cancel()
    }

    func viewDidLoad() {
        loadDetail()
    }

    func retryLoad() {
        loadDetail()
    }

    func toggleFavorite() {
        guard let currentDetail = state.detail else {
            state.errorMessage = "Load the name detail before saving."
            delegate?.nameDetailViewModelDidUpdate(self)
            return
        }

        guard !state.isSaving else { return }

        saveTask?.cancel()

        let newValue = !currentDetail.isFavorite
        state.isSaving = true
        state.errorMessage = nil
        delegate?.nameDetailViewModelDidUpdate(self)

        saveTask = Task { [weak self] in
            guard let self else { return }

            do {
                let updated = try await self.apiClient.updateFavorite(
                    id: self.nameID,
                    isFavorite: newValue
                )
                try Task.checkCancellation()

                self.state.isSaving = false
                self.state.detail = updated
                self.state.errorMessage = nil
                self.delegate?.nameDetailViewModelDidUpdate(self)
                self.onFavoriteUpdated?(updated)
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled {
                    return
                }
                self.state.isSaving = false
                self.state.errorMessage = "Could not update favorite. Please try again."
                self.delegate?.nameDetailViewModelDidUpdate(self)
            }
        }
    }

    private func loadDetail() {
        loadTask?.cancel()

        state.isLoading = true
        state.errorMessage = nil
        delegate?.nameDetailViewModelDidUpdate(self)

        loadTask = Task { [weak self] in
            guard let self else { return }

            do {
                let detail = try await self.apiClient.fetchDetail(id: self.nameID)
                try Task.checkCancellation()

                self.state.isLoading = false
                self.state.detail = detail
                self.state.errorMessage = nil
                self.delegate?.nameDetailViewModelDidUpdate(self)
            } catch is CancellationError {
                return
            } catch {
                if Task.isCancelled {
                    return
                }
                self.state.isLoading = false
                self.state.errorMessage = "Could not load this name. Pull back and try again."
                self.delegate?.nameDetailViewModelDidUpdate(self)
            }
        }
    }
}
