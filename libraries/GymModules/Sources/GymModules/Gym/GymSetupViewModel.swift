import Foundation
import SkipFuse
import Observation
import GymModels
import GymServices
import ManiLogger

private let logger = AppLogger(category: .auth)

public enum GymSetupState: Equatable {
    case loading
    /// Signed in, but the profile has no `assignedGymIds`.
    case needsGym
    case ready(gymIds: [String])
    case failed(String)
}

/// Decides whether a signed-in user can enter the app: they need at least one gym.
@MainActor
@Observable
public final class GymSetupViewModel {
    public private(set) var state: GymSetupState = .loading
    var gymName = ""
    var isWorking = false
    var errorMessage: String?

    private let gymService: GymServiceProtocol

    public init(gymService: GymServiceProtocol) {
        self.gymService = gymService
    }

    var canCreate: Bool {
        !gymName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    public func load(for account: AuthAccount) async {
        state = .loading
        do {
            let ids = try await gymService.assignedGymIds(for: account.uid)
            state = ids.isEmpty ? .needsGym : .ready(gymIds: ids)
        } catch {
            logger.error("Loading gyms for \(account.uid) failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    func createGym(for account: AuthAccount) {
        guard canCreate else { return }
        let name = gymName.trimmingCharacters(in: .whitespaces)
        errorMessage = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let gym = try await gymService.createGym(name: name, owner: account)
                gymName = ""
                state = .ready(gymIds: [gym.id])
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
