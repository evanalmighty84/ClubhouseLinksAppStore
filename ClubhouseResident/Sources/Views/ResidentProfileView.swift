import SwiftUI
import MapKit
import UIKit

struct CompletedProjectsResponse: Codable {
    let success: Bool?
    let projects: [ResidentCompletedProject]?
    let error: String?
}
extension Notification.Name {
    static let completedProjectSubmitted =
    Notification.Name("completedProjectSubmitted")
}

struct ResidentCompletedProject: Codable, Identifiable {
    let id: Int
    let resident_id: Int?
    let vendor_id: Int?
    let vendor_name: String?
    let service: String?
    let image_url: String?
    let approval_status: String?
    let moderation_status: String?
    let photo_rejection_reason: String?
}
struct AddressUpdateResponse: Codable {
    let success: Bool?
    let resident: AddressUpdatedResident
    let message: String?
    let error: String?
}

struct AddressUpdatedResident: Codable {
    let id: Int?
    let address: String?
    let display_area_name: String?
    let latitude: Double?
    let longitude: Double?
    let generated_area_id: Int?
}

struct NeighborVendorProject: Identifiable {
    let id: String
    let vendorId: Int
    let vendorName: String
    let service: String
    let personId: Int
    let firstName: String?
    let address: String?
    let distanceMiles: Double?
    let finishedPhotoUrl: String?
}

struct ResidentProfileView: View {

    @AppStorage("residentId") private var residentId = 0
    @AppStorage("residentFirstName") private var firstName = ""
    @AppStorage("residentLastName") private var lastName = ""
    @AppStorage("residentPhone") private var phone = ""
    @AppStorage("residentAddress") private var address = ""
    @AppStorage("residentNeighborhoodName") private var neighborhoodName = ""
    @AppStorage("residentDisplayAreaName") private var displayAreaName = ""
    @AppStorage("residentNeighborhoodId")
    private var residentNeighborhoodId = 0
    @AppStorage("supportResidentMode")
    private var supportResidentMode = false

    @AppStorage("vendorId")
    private var supportVendorId = 0

    @AppStorage("vendorCompanyName")
    private var supportVendorCompanyName = ""

    @State private var showingSupportResidentSwitcher = false

    @State private var isLeavingSupportMode = false

    @State private var supportModeError = ""

    @State private var isProfileFlipped = false




    @State private var completedProjects: [ResidentCompletedProject] = []
    @State private var completedProjectsLoading = false
    @State private var completedProjectsError = ""

    @State private var selectedNeighborService = "Nearby Neighbors"
    @State private var selectedNeighborVendor = "All Vendors"
    @State private var neighborVendors: [Vendor] = []
    @State private var isLoadingNeighborVendors = false
    @State private var neighborVendorsLoaded = false
    @State private var showingAccountSettings = false
    @StateObject private var addressAutocomplete = AddressAutocomplete()

    @State private var editableAddress = ""
    @State private var isSelectingAddress = false
    @State private var addressSaveMessage = ""
    @State private var addressSaveError = ""

    @MainActor
    private func returnToVendor() async {

        guard supportResidentMode,
        supportVendorId > 0 else {
            return
        }

        isLeavingSupportMode = true
        supportModeError = ""

        defer {
            isLeavingSupportMode = false
        }

        do {

            /*
             * First remove Aspen's temporary
             * resident notification subscription.
             */
            try await SupportResidentAPI.shared
            .clearResident(
                vendorId: supportVendorId
            )

            /*
             * Remove only the temporary resident
             * state from this Aspen device.
             *
             * Do NOT touch:
             *
             * accountType
             * vendorId
             * vendorCompanyName
             * vendorCategory
             * vendorLogoURL
             *
             * Aspen remains logged in.
             */
            residentId = 0
            firstName = ""
            lastName = ""
            phone = ""
            address = ""
            neighborhoodName = ""
            displayAreaName = ""

            UserDefaults.standard.removeObject(
                forKey: "residentNeighborhoodId"
            )

            supportResidentMode = false

            /*
             * Re-sync Aspen's vendor push
             * registration just to make sure
             * the normal vendor registration
             * remains current.
             */
            VendorPushRegistration
            .syncStoredToken()

        } catch {

            /*
             * IMPORTANT:
             * Do not leave resident mode locally
             * if the server failed to remove the
             * temporary notification subscription.
             */
            supportModeError =
            error.localizedDescription
        }
    }



    private var profileTopHeader: some View {
        Text("\(firstName) \(lastName)")
        .font(.largeTitle.bold())
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(.top, 12)
    }

    private var neighborProjects: [NeighborVendorProject] {
        neighborVendors
        .flatMap { vendor in
            let people = vendor.signed_up_people ?? []

            return people.compactMap { person -> NeighborVendorProject? in
                guard let photoUrl = person.finished_photo_url,
                !photoUrl.isEmpty else {
                    return nil
                }

                if let status = person.photo_approval_status,
                !status.isEmpty,
                status != "approved" {
                    return nil
                }

                return NeighborVendorProject(
                    id: "\(vendor.id)-\(person.id)",
                    vendorId: vendor.id,
                    vendorName: vendor.company_name,
                    service: vendor.category ?? "Home Service",
                    personId: person.id,
                    firstName: person.first_name,
                    address: person.address,
                    distanceMiles: person.distance_miles,
                    finishedPhotoUrl: photoUrl
                )
            }
        }
        .sorted {
            ($0.distanceMiles ?? 9999) < ($1.distanceMiles ?? 9999)
        }
    }
    private func hideKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }
    private var neighborServiceOptions:
    [String] {

        var services:
        [String] = []

        for vendor in neighborVendors {

            if let categories =
            vendor.categories {

                services.append(
                    contentsOf:
                    categories
                )
            }

            if let category =
            vendor.category,
            !category.isEmpty {

                services.append(
                    category
                )
            }
        }

        let cleaned =
        services
        .map {
            $0.trimmingCharacters(
                in:
                .whitespacesAndNewlines
            )
        }
        .filter {
            !$0.isEmpty
        }

        return [
            "Nearby Neighbors"
        ] +
        Array(
            Set(cleaned)
        )
        .sorted()
    }


    private var neighborVendorOptions:
    [String] {

        let vendors =
        neighborVendors
        .filter {
            vendor in

            if selectedNeighborService ==
            "Nearby Neighbors" {

                return true
            }

            let categories =
            vendor.categories ??
            []

            if categories.contains(
                selectedNeighborService
            ) {
                return true
            }

            return vendor.category ==
            selectedNeighborService
        }
        .map {
            $0.company_name
        }
        .filter {
            !$0.isEmpty
        }

        return [
            "All Vendors"
        ] +
        Array(
            Set(vendors)
        )
        .sorted()
    }

    // Vendor logos are stored as Cloudinary URLs in hoa_vendors.logo_url.
    // When no valid logo is available, show the existing generic bird video.
    private var selectedServicePartnerLogoURL: URL? {
        guard selectedNeighborVendor != "All Vendors",
              let selected = neighborVendors.first(where: {
                  $0.company_name == selectedNeighborVendor
              }),
              let logo = selected.logo_url?.trimmingCharacters(in: .whitespacesAndNewlines),
              !logo.isEmpty,
              let url = URL(string: logo),
              ["https", "http"].contains(url.scheme?.lowercased() ?? "")
        else { return nil }
        return url
    }

    private var filteredNeighborProjects: [NeighborVendorProject] {
        neighborProjects
        .filter { project in
            let serviceMatches = selectedNeighborService == "Nearby Neighbors" || project.service == selectedNeighborService
            let vendorMatches = selectedNeighborVendor == "All Vendors" || project.vendorName == selectedNeighborVendor
            return serviceMatches && vendorMatches
        }
        .prefix(10)
        .map { $0 }
    }

    private var supportModeBanner: some View {

        VStack(spacing: 12) {

            HStack(spacing: 8) {

                Image(
                    systemName:
                    "wrench.and.screwdriver.fill"
                )

                Text("SUPPORT MODE")
                .font(.caption.bold())
                .tracking(1.2)

                Spacer()

                Circle()
                .fill(.green)
                .frame(
                    width: 8,
                    height: 8
                )
            }
            .foregroundStyle(.orange)

            VStack(spacing: 4) {

                Text(
                    "Viewing \(firstName) \(lastName)"
                )
                .font(.headline.bold())
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

                if supportVendorCompanyName
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                .isEmpty == false {

                    Text(
                        "Supporting as \(supportVendorCompanyName)"
                    )
                    .font(.caption)
                    .foregroundStyle(
                        .white.opacity(0.65)
                    )
                }
            }

            HStack(spacing: 10) {

                Button {
                    showingSupportResidentSwitcher = true
                } label: {

                    Label(
                        "Switch Resident",
                        systemImage:
                        "person.2.fill"
                    )
                    .font(.caption.bold())
                    .frame(
                        maxWidth: .infinity
                    )
                    .padding(.vertical, 12)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(
                    .purple.opacity(0.85)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 14
                    )
                )

                Button {
                    Task {
                        await returnToVendor()
                    }
                } label: {

                    if isLeavingSupportMode {

                        ProgressView()
                        .tint(.white)
                        .frame(
                            maxWidth: .infinity
                        )
                        .padding(.vertical, 12)

                    } else {

                        Label(
                            "Return to Aspen",
                            systemImage:
                            "arrow.uturn.backward.circle.fill"
                        )
                        .font(.caption.bold())
                        .frame(
                            maxWidth: .infinity
                        )
                        .padding(.vertical, 12)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(
                    .orange.opacity(0.9)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: 14
                    )
                )
                .disabled(
                    isLeavingSupportMode
                )
            }

            if !supportModeError.isEmpty {

                Text(supportModeError)
                .font(.caption)
                .foregroundStyle(.red)
                .multilineTextAlignment(
                    .center
                )
            }
        }
        .padding()
        .background(
            .black.opacity(0.48)
        )
        .clipShape(
            RoundedRectangle(
                cornerRadius: 20
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: 20
            )
            .stroke(
                .orange.opacity(0.75),
                lineWidth: 1.5
            )
        )
        .shadow(
            color: .orange.opacity(0.2),
            radius: 10
        )
    }

    private var accountSettingsBadge: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                .fill(
                    LinearGradient(
                        colors: [.cyan.opacity(0.35), .purple.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 58, height: 58)
                .overlay(
                    Circle()
                    .stroke(.cyan.opacity(0.8), lineWidth: 1.5)
                )
                .shadow(color: .cyan.opacity(0.35), radius: 10)

                Image(systemName: "slider.horizontal.3")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
            }

            Text("Account Settings")
            .font(.caption.bold())
            .foregroundStyle(.white.opacity(0.88))
        }
    }



    private var profileAreaName: String {
        let cleanNeighborhood = neighborhoodName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDisplayArea = displayAreaName.trimmingCharacters(in: .whitespacesAndNewlines)

        if !cleanNeighborhood.isEmpty {
            return cleanNeighborhood
        }

        if !cleanDisplayArea.isEmpty {
            return cleanDisplayArea
        }

        return "Area not set"
    }
    private var isHoaResident: Bool {
        residentNeighborhoodId > 0 &&
        !neighborhoodName
        .trimmingCharacters(
            in: .whitespacesAndNewlines
        )
        .isEmpty
    }

    private var projectsTitle: String {
        if isHoaResident {
            return "Who My Neighbors Are Using"
        }

        return "Who My Neighbors Are Using"
    }

    private var projectsSubtitle: String {
        if isHoaResident {
            return "See trusted home service contractors used by neighbors near you in \(profileAreaName)."
        }

        return "See trusted home service contractors used by neighbors near you."
    }

    var body: some View {
        NeonBackground {
            ScrollView {
                VStack(spacing: 14) {

                    /*
                     * Aspen's support controls stay
                     * above the resident experience.
                     */
                    if supportResidentMode {
                        supportModeBanner
                    }

                    /*
                     * Resident name appears first.
                     */
                    profileTopHeader

                    /*
                     * Neighborhood / HOA updates
                     * appear directly below their name.
                     */
                    NeighborhoodUpdatesCarousel(
                        residentId: residentId,
                        neighborhoodName: profileAreaName,
                        showingAccountSettings:
                        $showingAccountSettings
                    )

                    /*
                     * Show the resident's home directly
                     * underneath the updates.
                     */
                    if !address
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                    .isEmpty {

                        AppleLookAroundCard(
                            address: address
                        )
                        .frame(height: 180)
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: 22
                            )
                        )
                    }

                    Text(
                        "Clubhouse Links is your portal to everyday home service contractors who have been used and trusted by your neighbors."
                    )
                    .font(
                        .subheadline.weight(
                            .semibold
                        )
                    )
                    .multilineTextAlignment(
                        .center
                    )
                    .foregroundStyle(
                        .white.opacity(0.82)
                    )
                    .padding(
                        .horizontal,
                        12
                    )

                    /*
                     * HOA residents:
                     *
                     * Crowley Park Projects /
                     * Cottonwood Park Projects
                     * comes BEFORE the service/project
                     * action area.
                     *
                     * Regular residents:
                     *
                     * Existing action area stays first,
                     * meaning Submit a Project remains
                     * their first major action.
                     */
                    if isHoaResident {

                        neighborProjectsCardBack

                        FlyingBirdHeroView(
                            completedProjects:
                            completedProjects,
                            completedProjectsLoading:
                            completedProjectsLoading,
                            completedProjectsError:
                            completedProjectsError
                        )

                    } else {

                        FlyingBirdHeroView(
                            completedProjects:
                            completedProjects,
                            completedProjectsLoading:
                            completedProjectsLoading,
                            completedProjectsError:
                            completedProjectsError
                        )

                        neighborProjectsCardBack
                    }

                    NavigationLink {
                        VendorDirectoryView()
                    } label: {
                        Text("View Vendor Directory")
                        .font(.headline)
                        .frame(
                            maxWidth:
                            .infinity
                        )
                        .padding()
                        .background(
                            LinearGradient(
                                colors: [
                                    .cyan,
                                    .purple
                                ],
                                startPoint:
                                .leading,
                                endPoint:
                                .trailing
                            )
                        )
                        .foregroundStyle(
                            .white
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: 18
                            )
                        )
                        .shadow(
                            color:
                            .cyan.opacity(0.5),
                            radius:
                            12
                        )
                    }

                    NeonCard(
                        title:
                        "Submit Vendor Request",
                        text:
                        "Request a contractor, service provider, or local business recommendation."
                    )

                    Spacer(
                        minLength:
                        90
                    )
                }
                .padding()
            }
            .sheet(
                isPresented:
                $showingSupportResidentSwitcher
            ) {
                SupportResidentPickerView()
            }
        }
        .onAppear {
            loadCompletedProjects()
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for:
                .completedProjectSubmitted
            )
        ) { _ in

            neighborVendorsLoaded =
            false

            neighborVendors
            .removeAll()

            loadCompletedProjects()

            loadNeighborVendorsIfNeeded(
                forceRefresh:
                true
            )
        }
        .sheet(
            isPresented:
            $showingAccountSettings
        ) {
            AccountSettingsView()
        }
    }

    private var flippableProfileCard: some View {
        ZStack {
            profileCardFront
            .opacity(isProfileFlipped ? 0 : 1)
            .rotation3DEffect(
                .degrees(isProfileFlipped ? 180 : 0),
                axis: (x: 0, y: 1, z: 0)
            )

            neighborProjectsCardBack
            .opacity(isProfileFlipped ? 1 : 0)
            .rotation3DEffect(
                .degrees(isProfileFlipped ? 0 : -180),
                axis: (x: 0, y: 1, z: 0)
            )
        }
        .animation(.spring(response: 0.55, dampingFraction: 0.78), value: isProfileFlipped)
    }

    private var profileCardFront: some View {
        VStack(spacing: 10) {
            if completedProjectsLoading {
                profileInfoOnlySlide
                .overlay(
                    ProgressView()
                    .tint(.cyan)
                    .padding(.top, 150)
                )
            } else {
                TabView {
                    profileInfoOnlySlide

                    ForEach(completedProjects) { project in
                        profileProjectSlide(project)
                    }
                }
                .frame(height: 520)
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: completedProjects.isEmpty ? .never : .automatic))
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .shadow(color: .cyan.opacity(0.25), radius: 10)
    }

    private var profileInfoOnlySlide: some View {
        VStack(spacing: 10) {
            FlyingBirdSpriteHeroView()
            if address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                missingAddressCard
            } else {
                AppleLookAroundCard(address: address)
                .frame(height: 110)
                .contentShape(Rectangle())
                .onTapGesture {
                    flipToNeighborProjects()
                }
            }

            residentInfoHeader

            if !completedProjectsError.isEmpty {
                Text(completedProjectsError)
                .font(.caption)
                .foregroundStyle(.red.opacity(0.9))
                .multilineTextAlignment(.center)
                .padding(.top, 4)
            } else if completedProjects.isEmpty && !completedProjectsLoading {
                Text("Your completed projects will be shown here.")
                .font(.caption.bold())
                .foregroundStyle(.white.opacity(0.65))
                .padding(.top, 4)
            }

            Text("Swipe to see your completed projects")
            .font(.caption.bold())
            .foregroundStyle(.cyan.opacity(0.95))

            Text("Tap to see neighbor projects near you")
            .font(.caption.bold())
            .foregroundStyle(
                LinearGradient(
                    colors: [
                        Color.yellow,
                        Color.orange,
                        Color.yellow.opacity(0.9)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .contentShape(Rectangle())
            .onTapGesture {
                flipToNeighborProjects()
            }

        }
        .frame(maxWidth: .infinity)
    }
    private func flipToNeighborProjects() {
        withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
            isProfileFlipped = true
        }
    }

    private func profileProjectSlide(_ project: ResidentCompletedProject) -> some View {
        VStack(spacing: 12) {
            residentInfoHeader

            HStack(alignment: .center, spacing: 12) {
                AsyncImage(url: URL(string: project.image_url ?? "")) { image in
                    image
                    .resizable()
                    .scaledToFill()
                } placeholder: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                        .fill(.black.opacity(0.25))

                        ProgressView()
                        .tint(.cyan)
                    }
                }
                .frame(width: 110, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                VStack(alignment: .leading, spacing: 5) {
                    Text(project.vendor_name ?? "Vendor")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    Text(project.service ?? "Service")
                    .font(.subheadline.bold())
                    .foregroundStyle(.cyan)
                    .lineLimit(1)

                    approvalBadge(project.approval_status ?? "pending_review")

                    if let reason = project.photo_rejection_reason, !reason.isEmpty {
                        Text(reason)
                        .font(.caption2)
                        .foregroundStyle(.red.opacity(0.9))
                        .lineLimit(1)
                    }
                }

                Spacer()
            }
            .padding()
            .background(.black.opacity(0.20))
            .clipShape(RoundedRectangle(cornerRadius: 18))

            Text("Tap profile card to see neighbor projects")
            .font(.caption.bold())
            .foregroundStyle(.cyan.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
    }
    private var missingAddressCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.magnifyingglass")
            .font(.system(size: 38, weight: .semibold))
            .foregroundStyle(.cyan)

            Text("What’s your address?")
            .font(.title2.bold())
            .foregroundStyle(.white)

            Text("Add your address to unlock Look Around, nearby vendors, and neighbor projects around you.")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.72))
            .multilineTextAlignment(.center)
            .lineSpacing(3)

            addressAutocompleteInput

            if !addressSaveMessage.isEmpty {
                Text(addressSaveMessage)
                .font(.caption.bold())
                .foregroundStyle(.green)
                .multilineTextAlignment(.center)
            }

            if !addressSaveError.isEmpty {
                Text(addressSaveError)
                .font(.caption.bold())
                .foregroundStyle(.orange)
                .multilineTextAlignment(.center)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.22))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
            .stroke(.cyan.opacity(0.55), lineWidth: 1)
        )
        .onAppear {
            editableAddress = address
        }
    }
    private var addressAutocompleteInput: some View {
        VStack(spacing: 12) {
            TextField(
                "Start typing your address",
                text: $editableAddress
            )
            .font(.headline)
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(
                LinearGradient(
                    colors: [
                        .white.opacity(0.08),
                        .purple.opacity(0.10)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                .stroke(.cyan.opacity(0.65), lineWidth: 1.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .keyboardType(.default)
            .textInputAutocapitalization(.words)
            .textContentType(.fullStreetAddress)
            .autocorrectionDisabled()
            .onChange(of: editableAddress) { newValue in
                addressSaveMessage = ""
                addressSaveError = ""

                guard !isSelectingAddress else {
                    return
                }

                addressAutocomplete.updateQuery(newValue)
            }

            if !addressAutocomplete.errorMessage.isEmpty {
                Text("Address suggestions are temporarily unavailable. You can still enter your address manually.")
                .foregroundStyle(.orange)
                .font(.caption)
                .multilineTextAlignment(.center)
            }

            if !addressAutocomplete.suggestions.isEmpty {
                residentAddressSuggestionsList
            }

            Button {
                saveManualAddress()
            } label: {
                Text("Save Address")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(
                    LinearGradient(
                        colors: [.cyan, .purple],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: .cyan.opacity(0.35), radius: 10)
            }
        }
    }
    private var residentAddressSuggestionsList: some View {
        VStack(spacing: 0) {
            ForEach(
                Array(addressAutocomplete.suggestions.enumerated()),
                id: \.offset
            ) { index, suggestion in
                Button {
                    selectResidentAddressSuggestion(suggestion)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(.cyan)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(suggestion.title)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)

                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                                .multilineTextAlignment(.leading)
                            }
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                        .foregroundStyle(.white.opacity(0.45))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .buttonStyle(.plain)

                if index < addressAutocomplete.suggestions.count - 1 {
                    Divider()
                    .overlay(.white.opacity(0.12))
                }
            }
        }
        .background(.black.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
            .stroke(.cyan.opacity(0.35), lineWidth: 1)
        )
    }
    private func selectResidentAddressSuggestion(
    _ suggestion: MKLocalSearchCompletion
    ) {
        addressSaveMessage = ""
        addressSaveError = ""
        hideKeyboard()

        let request = MKLocalSearch.Request(completion: suggestion)
        request.resultTypes = .address

        MKLocalSearch(request: request).start { response, error in
            DispatchQueue.main.async {
                if let error {
                    addressSaveError = "Unable to verify address: \(error.localizedDescription)"
                    return
                }

                guard let mapItem = response?.mapItems.first else {
                    addressSaveError = "Unable to find that address."
                    return
                }

                isSelectingAddress = true

                if let formattedAddress = mapItem.placemark.title,
                !formattedAddress.isEmpty {
                    editableAddress = formattedAddress
                } else {
                    editableAddress = [
                        suggestion.title,
                        suggestion.subtitle
                    ]
                    .filter { !$0.isEmpty }
                    .joined(separator: ", ")
                }

                addressAutocomplete.clear()

                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    isSelectingAddress = false
                    saveManualAddress()
                }
            }
        }
    }

    private func saveManualAddress() {
        let trimmedAddress = editableAddress.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !trimmedAddress.isEmpty else {
            addressSaveError = "Please enter your address."
            return
        }

        addressSaveError = ""
        addressSaveMessage = "Saving address..."

        saveAddressToBackend(trimmedAddress)
    }
    private func saveAddressToBackend(_ trimmedAddress: String) {
        guard residentId > 0 else {
            saveAddressLocally(trimmedAddress)
            return
        }

        let urlString = "https://crm-function-app-5d4de511071d.herokuapp.com/server/resident_function/api/residents/profile/\(residentId)/address"

        guard let url = URL(string: urlString) else {
            addressSaveError = "Invalid address update URL."
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: String] = [
            "address": trimmedAddress
        ]

        do {
            request.httpBody = try JSONSerialization.data(
                withJSONObject: payload,
                options: []
            )
        } catch {
            addressSaveError = "Could not prepare address update."
            return
        }

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                DispatchQueue.main.async {
                    addressSaveError = error.localizedDescription
                }
                return
            }

            guard let data else {
                DispatchQueue.main.async {
                    addressSaveError = "No response from server."
                }
                return
            }

            do {
                let decoded = try JSONDecoder().decode(AddressUpdateResponse.self, from: data)

                DispatchQueue.main.async {
                    if decoded.success == true {
                        address = decoded.resident.address ?? trimmedAddress
                        displayAreaName =
                        decoded.resident.display_area_name ??
                        displayAreaFromAddress(trimmedAddress) ??
                        "Local Customer Area"

                        addressAutocomplete.clear()
                        addressSaveError = ""
                        addressSaveMessage = "Address saved."
                        hideKeyboard()

                        // Important: force nearby projects/vendors to reload
                        neighborVendorsLoaded = false
                        neighborVendors = []
                        loadNeighborVendorsIfNeeded()

                    } else {
                        addressSaveError = decoded.error ?? "Could not save address."
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    print("Address update decode error:", error)
                    print(String(data: data, encoding: .utf8) ?? "")

                    // Fallback so the UI still works
                    saveAddressLocally(trimmedAddress)
                }
            }
        }.resume()
    }
    private func saveAddressLocally(_ trimmedAddress: String) {
        address = trimmedAddress

        if let areaFromAddress = displayAreaFromAddress(trimmedAddress) {
            displayAreaName = areaFromAddress
        } else {
            displayAreaName = "Local Customer Area"
        }

        addressAutocomplete.clear()
        addressSaveError = ""
        addressSaveMessage = "Address saved locally."
        hideKeyboard()
    }
    private func displayAreaFromAddress(_ address: String) -> String? {
        let parts = address
        .split(separator: ",")
        .map {
            String($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard parts.count >= 3 else {
            return nil
        }

        let city = parts[1]

        let stateZipPart = parts[2]
        .split(separator: " ")
        .map(String.init)

        guard let state = stateZipPart.first else {
            return nil
        }

        if city.isEmpty || state.isEmpty {
            return nil
        }

        return "\(city), \(state)"
    }
    private var residentInfoHeader: some View {
        VStack(spacing: 14) {
            Button {
                showingAccountSettings = true
            } label: {
                accountSettingsBadge
                .padding(.top, 8)
            }
            .buttonStyle(.plain)

            Text(profileAreaName)
            .font(.title2.bold())
            .foregroundStyle(.cyan)

            Text(phone)
            .font(.title3)
            .foregroundStyle(.white.opacity(0.82))

            Text(address)
            .font(.title3)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white.opacity(0.72))
        }
    }

    private var servicePartnerBirdPlaceholder: some View {
        LoopingBirdVideoView(
            resourceName: "clubhouse-bird-newproject",
            fileExtension: "mp4"
        )
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityLabel("Clubhouse Links sample Service Partner video")
    }

    private var neighborProjectsCardBack: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(projectsTitle)
            .font(.title.bold())
            .foregroundStyle(.white)

            Text(projectsSubtitle)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.72))
            .lineSpacing(3)

            VStack(alignment: .leading, spacing: 10) {
                Text("Service")
                .font(.headline)
                .foregroundStyle(.cyan)

                Picker("Service", selection: $selectedNeighborService) {
                    ForEach(neighborServiceOptions, id: \.self) { service in
                        Text(service).tag(service)
                    }
                }
                .pickerStyle(.menu)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Vendor")
                .font(.headline)
                .foregroundStyle(.cyan)

                Picker("Vendor", selection: $selectedNeighborVendor) {
                    ForEach(neighborVendorOptions, id: \.self) { vendor in
                        Text(vendor).tag(vendor)
                    }
                }
                .pickerStyle(.menu)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }

            if selectedNeighborVendor != "All Vendors" {
                VStack(alignment: .leading, spacing: 10) {
                    if let logoURL = selectedServicePartnerLogoURL {
                        AsyncImage(url: logoURL) { phase in
                            switch phase {
                            case .success(let logo):
                                GeometryReader { geometry in
                                    logo
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: geometry.size.width, height: geometry.size.height)
                                        .clipped()
                                }
                                .frame(height: 200)
                            case .empty:
                                ProgressView()
                                    .tint(.cyan)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 200)
                            case .failure:
                                servicePartnerBirdPlaceholder
                            @unknown default:
                                servicePartnerBirdPlaceholder
                            }
                        }
                        .frame(height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    } else {
                        servicePartnerBirdPlaceholder
                    }

                    Text(selectedNeighborVendor)
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                }
            } else if isLoadingNeighborVendors {
                ProgressView()
                .tint(.cyan)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
} else if filteredNeighborProjects.isEmpty {

VStack(
spacing: 14
) {

Group {
    if neighborhoodName.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare("Marina Vista Estates") == .orderedSame,
       let url = URL(string: "https://res.cloudinary.com/drna15e8q/image/upload/v1796879335/Marina_Vista_Poolside_Sunset_Poster_iz5qxg.png") {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
            case .empty:
                ProgressView().tint(.cyan)
            case .failure:
                Image(systemName: "house.and.flag").font(.largeTitle).foregroundStyle(.cyan)
            @unknown default:
                Image(systemName: "house").font(.largeTitle).foregroundStyle(.cyan)
            }
        }
    } else {
        Image("neighborhood-projects-placeholder")
            .resizable()
            .scaledToFill()
    }
}
.frame(
maxWidth:
.infinity
)
.frame(
height:
180
)
.clipShape(
RoundedRectangle(
cornerRadius:
18
)
)

Text(
"This is where you will see your neighbors' projects when they have work done."
)
.font(
.subheadline.weight(
.semibold
)
)
.foregroundStyle(
.white.opacity(
0.78
)
)
.multilineTextAlignment(
.center
)
.padding(
.horizontal,
8
)
}

}  else {
                TabView {
                    ForEach(filteredNeighborProjects) { project in
                        neighborProjectSlide(project)
                        .padding(.horizontal, 4)
                    }
                }
                .frame(height: 200)
                .tabViewStyle(.page(indexDisplayMode: .automatic))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [.cyan.opacity(0.13), .purple.opacity(0.24)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
            .stroke(.cyan.opacity(0.55), lineWidth: 1)
        )
        .onAppear {
            loadNeighborVendorsIfNeeded(forceRefresh: true)
        }
    }

    private func neighborProjectSlide(_ project: NeighborVendorProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                if let imageUrl = project.finishedPhotoUrl,
                !imageUrl.isEmpty,
                let url = URL(string: imageUrl) {
                    AsyncImage(url: url) { image in
                        image
                        .resizable()
                        .scaledToFill()
                    } placeholder: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14)
                            .fill(.black.opacity(0.25))
                            ProgressView()
                            .tint(.cyan)
                        }
                    }
                    .frame(width: 110, height: 90)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14)
                        .fill(.black.opacity(0.25))

                        Image(systemName: "house.and.flag.fill")
                        .font(.title)
                        .foregroundStyle(.cyan)
                    }
                    .frame(width: 110, height: 90)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(project.vendorName)
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    Text(project.service)
                    .font(.subheadline.bold())
                    .foregroundStyle(.cyan)

                    if let firstName = project.firstName, !firstName.isEmpty {
                        Text("\(firstName) used this contractor")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                    }

                    if let distance = project.distanceMiles {
                        Text(String(format: "%.1f miles away", distance))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }

            if let address = project.address, !address.isEmpty {
                Text(address)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
            .stroke(.purple.opacity(0.45), lineWidth: 1)
        )
    }



    private func approvalBadge(_ status: String) -> some View {
        let displayText: String
        let color: Color

        switch status {
        case "approved":
            displayText = "Approved"
            color = .green
        case "rejected":
            displayText = "Rejected"
            color = .red
        case "pending_review":
            displayText = "Review"
            color = .orange
        case "not_submitted":
            displayText = "No Photo"
            color = .gray
        default:
            displayText = "Pending"
            color = .yellow
        }

        return Text(displayText)
        .font(.caption.bold())
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.15))
        .clipShape(Capsule())
    }

    private func loadCompletedProjects() {
        guard residentId > 0 else {
            completedProjectsError = "Resident profile not found."
            return
        }

        completedProjectsLoading = true
        completedProjectsError = ""

        let urlString = "https://crm-function-app-5d4de511071d.herokuapp.com/server/resident_function/api/residents/completed-projects/\(residentId)"

        guard let url = URL(string: urlString) else {
            completedProjectsLoading = false
            completedProjectsError = "Invalid completed projects URL."
            return
        }

        URLSession.shared.dataTask(with: url) { data, _, error in
            DispatchQueue.main.async {
                completedProjectsLoading = false
            }

            if let error = error {
                DispatchQueue.main.async {
                    completedProjectsError = error.localizedDescription
                }
                return
            }

            guard let data = data else {
                DispatchQueue.main.async {
                    completedProjectsError = "No completed projects found."
                }
                return
            }

            do {
                let decoded = try JSONDecoder().decode(CompletedProjectsResponse.self, from: data)

                DispatchQueue.main.async {
                    if decoded.success == true {
                        completedProjects = decoded.projects ?? []
                    } else {
                        completedProjectsError = decoded.error ?? "Could not load completed projects."
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    completedProjectsError = String(data: data, encoding: .utf8) ?? "Could not decode completed projects."
                }
                print(error)
                print(String(data: data, encoding: .utf8) ?? "")
            }
        }.resume()
    }



    private func loadNeighborVendorsIfNeeded(
    forceRefresh: Bool = false
    ) {
        if neighborVendorsLoaded && !forceRefresh {
            return
        }

        guard residentId > 0 else {
            return
        }

        neighborVendorsLoaded = true
        isLoadingNeighborVendors = true

        let urlString =
        "https://crm-function-app-5d4de511071d.herokuapp.com/server/resident_function/api/residents/vendors/\(residentId)"

        guard let url = URL(string: urlString) else {
            isLoadingNeighborVendors = false
            neighborVendorsLoaded = false
            return
        }

        URLSession.shared.dataTask(with: url) {
            data,
            _,
            error in

            DispatchQueue.main.async {
                isLoadingNeighborVendors = false
            }

            if let error {
                DispatchQueue.main.async {
                    neighborVendorsLoaded = false
                }

                print(
                    "neighbor vendor error:",
                    error.localizedDescription
                )
                return
            }

            guard let data else {
                DispatchQueue.main.async {
                    neighborVendorsLoaded = false
                }

                print("No neighbor vendor data found.")
                return
            }

            do {
                let decoded = try JSONDecoder().decode(
                    VendorResponse.self,
                    from: data
                )

                DispatchQueue.main.async {
                    if decoded.success == true {
                        neighborVendors =
                        decoded.vendors ?? []
                    } else {
                        neighborVendorsLoaded = false

                        print(
                            decoded.error ??
                            "Could not load neighbor vendors."
                        )
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    neighborVendorsLoaded = false
                }

                print(
                    "neighbor vendor decode error:",
                    error
                )

                print(
                    String(
                        data: data,
                        encoding: .utf8
                    ) ?? ""
                )
            }
        }
        .resume()
    }








}

struct AppleLookAroundCard: View {
    let address: String

    @State private var lookAroundScene: MKLookAroundScene?
    @State private var isLoading = true
    @State private var didFail = false

    var body: some View {
        ZStack {
            if let lookAroundScene {
                LookAroundControllerView(scene: lookAroundScene)
                .frame(height: 110)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(
                    LinearGradient(
                        colors: [
                            .black.opacity(0.02),
                            .black.opacity(0.32)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                )
            } else {
                fallbackMapCard
            }

            if isLoading {
                ProgressView()
                .tint(.cyan)
            }
        }
        .task {
            await loadLookAroundScene()
        }
    }

    private var fallbackMapCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18)
            .fill(.black.opacity(0.22))

            VStack(spacing: 6) {
                Image(systemName: didFail ? "map" : "binoculars.fill")
                .font(.system(size: 28))
                .foregroundStyle(.cyan)

                Text(didFail ? "Look Around unavailable here" : "Loading Apple Look Around")
                .font(.caption.bold())
                .foregroundStyle(.white.opacity(0.75))
            }
        }
        .frame(height: 110)
        .frame(maxWidth: .infinity)
    }

    private func loadLookAroundScene() async {
        guard !address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            await MainActor.run {
                isLoading = false
                didFail = true
            }
            return
        }

        do {
            let placemarks = try await CLGeocoder().geocodeAddressString(address)

            guard let coordinate = placemarks.first?.location?.coordinate else {
                await MainActor.run {
                    isLoading = false
                    didFail = true
                }
                return
            }

            let request = MKLookAroundSceneRequest(coordinate: coordinate)
            let scene = try await request.scene

            await MainActor.run {
                self.lookAroundScene = scene
                self.isLoading = false
                self.didFail = scene == nil
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.didFail = true
            }
        }
    }
}

struct LookAroundControllerView: UIViewControllerRepresentable {
    let scene: MKLookAroundScene

    func makeUIViewController(context: Context) -> MKLookAroundViewController {
        let controller = MKLookAroundViewController(scene: scene)
        controller.isNavigationEnabled = false
        controller.showsRoadLabels = false
        return controller
    }

    func updateUIViewController(_ controller: MKLookAroundViewController, context: Context) {
        controller.scene = scene
    }
}