import XCTest
@testable import ProMomStarter

@MainActor
final class NameSparkViewModelTests: XCTestCase {

    func testUpdateStartingLetterKeepsSingleUppercaseCharacter() {
        let viewModel = NameSparkViewModel(apiClient: MockNameSparkAPIClient())

        viewModel.updateStartingLetter("mila")

        XCTAssertEqual(viewModel.state.startingLetter, "M")
    }

    func testToggleOriginAddsAndRemovesSelection() {
        let viewModel = NameSparkViewModel(apiClient: MockNameSparkAPIClient())

        viewModel.toggleOrigin(.arabic)
        XCTAssertEqual(viewModel.state.selectedOrigins, [.arabic])

        viewModel.toggleOrigin(.arabic)
        XCTAssertTrue(viewModel.state.selectedOrigins.isEmpty)
    }

    func testFindNamesSuccessPopulatesResultsAndClearsLoading() async {
        let stub: [NameSearchResult] = [
            .fixture(id: "ayla", name: "Ayla", isFavorite: false),
            .fixture(id: "amir", name: "Amir", isFavorite: true),
        ]
        let api = MockNameSparkAPIClient()
        api.searchStub = .success(stub)

        let viewModel = NameSparkViewModel(apiClient: api)
        viewModel.updateStartingLetter("A")

        let spy = NameSparkDelegateSpy()
        viewModel.delegate = spy

        viewModel.findNames()
        await spy.waitForIdle(viewModel: viewModel)

        XCTAssertFalse(viewModel.state.isLoading)
        XCTAssertTrue(viewModel.state.hasPerformedSearch)
        XCTAssertEqual(viewModel.state.results.map(\.id), ["ayla", "amir"])
        XCTAssertNil(viewModel.state.errorMessage)
    }

    func testFindNamesFailureClearsResultsAndSurfacesErrorMessage() async {
        let api = MockNameSparkAPIClient()
        api.searchStub = .failure(HTTPClientError.invalidStatusCode(500))

        let viewModel = NameSparkViewModel(apiClient: api)
        viewModel.toggleOrigin(.arabic)

        let spy = NameSparkDelegateSpy()
        viewModel.delegate = spy

        viewModel.findNames()
        await spy.waitForIdle(viewModel: viewModel)

        XCTAssertFalse(viewModel.state.isLoading)
        XCTAssertTrue(viewModel.state.hasPerformedSearch)
        XCTAssertTrue(viewModel.state.results.isEmpty)
        XCTAssertNotNil(viewModel.state.errorMessage)
    }

    func testFindNamesSendsSortedOriginsAndUppercaseLetter() async {
        let api = MockNameSparkAPIClient()
        api.searchStub = .success([])

        let viewModel = NameSparkViewModel(apiClient: api)
        viewModel.toggleOrigin(.latin)
        viewModel.toggleOrigin(.arabic)
        viewModel.updateStartingLetter("a")
        viewModel.setGender(at: 1)

        let spy = NameSparkDelegateSpy()
        viewModel.delegate = spy

        viewModel.findNames()
        await spy.waitForIdle(viewModel: viewModel)

        let request = try? XCTUnwrap(api.lastSearchRequest)
        XCTAssertEqual(request?.origins, [.arabic, .latin])
        XCTAssertEqual(request?.startingLetter, "A")
        XCTAssertEqual(request?.gender, .girl)
    }

    func testApplyFavoriteUpdateSyncsMatchingResultRow() {
        let viewModel = NameSparkViewModel(apiClient: MockNameSparkAPIClient())
        viewModel.stateForTesting.results = [
            .fixture(id: "ayla", name: "Ayla", isFavorite: false),
            .fixture(id: "amir", name: "Amir", isFavorite: false),
        ]

        let updated = NameDetail.fixture(id: "ayla", isFavorite: true)
        viewModel.applyFavoriteUpdate(updated)

        XCTAssertTrue(viewModel.state.results[0].isFavorite)
        XCTAssertFalse(viewModel.state.results[1].isFavorite)
    }

    func testShowSavedOnlyFiltersDisplayedResults() {
        let viewModel = NameSparkViewModel(apiClient: MockNameSparkAPIClient())
        viewModel.stateForTesting.results = [
            .fixture(id: "ayla", name: "Ayla", isFavorite: false),
            .fixture(id: "amir", name: "Amir", isFavorite: true),
        ]

        viewModel.setShowSavedOnly(true)

        XCTAssertEqual(viewModel.displayedResults.map(\.id), ["amir"])
        XCTAssertEqual(viewModel.savedResultsCount, 1)
    }
}

// MARK: - Test helpers

@MainActor
private final class NameSparkDelegateSpy: NameSparkViewModelDelegate {
    private(set) var updateCount = 0

    func nameSparkViewModelDidUpdate(_ viewModel: NameSparkViewModel) {
        updateCount += 1
    }

    func waitForIdle(viewModel: NameSparkViewModel, timeout: TimeInterval = 1) async {
        let deadline = Date().addingTimeInterval(timeout)
        while viewModel.state.isLoading && Date() < deadline {
            await Task.yield()
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}

private final class MockNameSparkAPIClient: NameSparkAPIClientProtocol {
    enum Stub<T> {
        case success(T)
        case failure(Error)
    }

    var searchStub: Stub<[NameSearchResult]> = .success([])
    var detailStub: Stub<NameDetail> = .failure(HTTPClientError.invalidResponse)
    var favoriteStub: Stub<NameDetail> = .failure(HTTPClientError.invalidResponse)

    private(set) var lastSearchRequest: NameSparkSearchRequest?

    func search(request: NameSparkSearchRequest) async throws -> [NameSearchResult] {
        lastSearchRequest = request
        switch searchStub {
        case let .success(value):
            return value
        case let .failure(error):
            throw error
        }
    }

    func fetchDetail(id: String) async throws -> NameDetail {
        switch detailStub {
        case let .success(value):
            return value
        case let .failure(error):
            throw error
        }
    }

    func updateFavorite(id: String, isFavorite: Bool) async throws -> NameDetail {
        switch favoriteStub {
        case let .success(value):
            return value
        case let .failure(error):
            throw error
        }
    }
}

private extension NameSearchResult {
    static func fixture(
        id: String,
        name: String,
        gender: NameGender = .girl,
        origin: NameOrigin = .arabic,
        matchScore: Int = 0,
        isFavorite: Bool
    ) -> NameSearchResult {
        NameSearchResult(
            id: id,
            name: name,
            meaning: "Test meaning.",
            gender: gender,
            origin: origin,
            matchScore: matchScore,
            isFavorite: isFavorite
        )
    }
}

private extension NameDetail {
    static func fixture(
        id: String,
        name: String = "Test",
        gender: NameGender = .girl,
        origin: NameOrigin = .arabic,
        isFavorite: Bool
    ) -> NameDetail {
        NameDetail(
            id: id,
            name: name,
            meaning: "Test meaning.",
            gender: gender,
            origin: origin,
            styles: ["Test"],
            popularity: "Popular",
            insight: "Test insight.",
            isFavorite: isFavorite
        )
    }
}
