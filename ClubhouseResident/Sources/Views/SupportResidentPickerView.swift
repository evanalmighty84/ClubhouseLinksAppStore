import SwiftUI

struct SupportResidentPickerView: View {

    @Environment(\.dismiss)
    private var dismiss

    @AppStorage("vendorId")
    private var vendorId = 0

    @AppStorage("supportResidentMode")
    private var supportResidentMode = false

    @AppStorage("residentId")
    private var residentId = 0

    @AppStorage("residentFirstName")
    private var firstName = ""

    @AppStorage("residentLastName")
    private var lastName = ""

    @AppStorage("residentPhone")
    private var phone = ""

    @AppStorage("residentAddress")
    private var address = ""

    @AppStorage("residentNeighborhoodId")
    private var neighborhoodId = 0

    @AppStorage("residentNeighborhoodName")
    private var neighborhoodName = ""

    @State private var vendorPreview = false
    @State private var searchText = ""
    @State private var residents: [SupportResident] = []

    @State private var isSearching = false
    @State private var switchingResidentId: Int?
    @State private var errorMessage = ""

    var body: some View {
        NavigationStack {
            NeonBackground {
                VStack(spacing: 18) {

                    Text("Support Mode")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)

                    if vendorId == 35 {
                        Picker("Account", selection: $vendorPreview) {
                            Text("Residents").tag(false)
                            Text("Vendors").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    if vendorPreview && vendorId == 35 {
                        SupportVendorPreviewView()
                    } else {
                    Text(
                        "Search for the resident account you want to troubleshoot."
                    )
                    .font(.subheadline)
                    .foregroundStyle(
                        .white.opacity(0.7)
                    )
                    .multilineTextAlignment(.center)

                    HStack(spacing: 10) {

                        TextField(
                            "Name, phone, address or ID",
                            text: $searchText
                        )
                        .textFieldStyle(.plain)
                        .foregroundStyle(.white)
                        .submitLabel(.search)
                        .onSubmit {
                            Task {
                                await search()
                            }
                        }

                        Button {
                            Task {
                                await search()
                            }
                        } label: {
                            Image(
                                systemName:
                                "magnifyingglass"
                            )
                            .font(.headline.bold())
                            .foregroundStyle(.white)
                            .padding(12)
                            .background(.cyan)
                            .clipShape(Circle())
                        }
                    }
                    .padding()
                    .background(
                        .white.opacity(0.08)
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: 18
                        )
                    )

                    if isSearching {
                        ProgressView(
                            "Searching residents..."
                        )
                        .tint(.cyan)
                        .foregroundStyle(.white)
                    }

                    if !errorMessage.isEmpty {
                        Text(errorMessage)
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(
                            .center
                        )
                    }

                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(residents) {
                                resident in

                                residentRow(resident)
                            }
                        }
                    }
                    }
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(
                    placement: .topBarTrailing
                ) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(.cyan)
                }
            }
        }
    }

    private func residentRow(
    _ resident: SupportResident
    ) -> some View {

        Button {
            Task {
                await switchToResident(
                    resident
                )
            }
        } label: {

            HStack(spacing: 14) {

                Image(
                    systemName:
                    "person.crop.circle.fill"
                )
                .font(.system(size: 38))
                .foregroundStyle(.cyan)

                VStack(
                    alignment: .leading,
                    spacing: 5
                ) {

                    Text(resident.displayName)
                    .font(.headline.bold())
                    .foregroundStyle(.white)

                    if let address =
                    resident.address,
                    !address.isEmpty {

                        Text(address)
                        .font(.caption)
                        .foregroundStyle(
                            .white.opacity(0.68)
                        )
                        .multilineTextAlignment(
                            .leading
                        )
                    }

                    if let phone =
                    resident.phone,
                    !phone.isEmpty {

                        Text(phone)
                        .font(.caption2)
                        .foregroundStyle(
                            .cyan.opacity(0.9)
                        )
                    }

                    Text(
                        "Resident ID: \(resident.id)"
                    )
                    .font(.caption2)
                    .foregroundStyle(
                        .white.opacity(0.45)
                    )
                }

                Spacer()

                if switchingResidentId ==
                resident.id {

                    ProgressView()
                    .tint(.cyan)

                } else {

                    Image(
                        systemName:
                        "chevron.right"
                    )
                    .foregroundStyle(
                        .white.opacity(0.5)
                    )
                }
            }
            .padding()
            .background(
                .white.opacity(0.08)
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: 20
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(
            switchingResidentId != nil
        )
    }

    @MainActor
    private func search() async {

        let term =
        searchText.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard term.count >= 2 else {
            residents = []
            errorMessage =
            "Enter at least 2 characters."
            return
        }

        isSearching = true
        errorMessage = ""

        defer {
            isSearching = false
        }

        do {
            residents =
            try await
            SupportResidentAPI.shared
            .searchResidents(
                vendorId: vendorId,
                search: term
            )

            if residents.isEmpty {
                errorMessage =
                "No residents matched that search."
            }

        } catch {
            residents = []
            errorMessage =
            error.localizedDescription
        }
    }

    @MainActor
    private func switchToResident(
    _ selectedResident: SupportResident
    ) async {

        switchingResidentId =
        selectedResident.id

        errorMessage = ""

        defer {
            switchingResidentId = nil
        }

        do {
            let resident =
            try await
            SupportResidentAPI.shared
            .switchResident(
                vendorId: vendorId,
                residentId:
                selectedResident.id
            )

            /*
             * IMPORTANT:
             *
             * We do NOT change accountType or vendorId.
             * Aspen remains the signed-in vendor.
             *
             * These resident values are temporary local
             * support-view values.
             */
            SupportAdminAccess.shared.clear()
            residentId = resident.id
            firstName =
            resident.first_name ?? ""
            lastName =
            resident.last_name ?? ""
            phone =
            resident.phone ?? ""
            address =
            resident.address ?? ""

            neighborhoodId =
            resident.neighborhood_id ?? 0

            neighborhoodName =
            resident.neighborhood_name ?? ""

            supportResidentMode = true

            dismiss()

        } catch {
            errorMessage =
            error.localizedDescription
        }
    }
}

// Separate read-only view: never changes the signed-in vendor or device registration.
private struct SupportVendorPreviewView: View {
    struct Community: Decodable, Identifiable {
        let id: Int
        let name: String
        let city: String?
        let state: String?
    }
    struct Vendor: Decodable, Identifiable {
        let id: Int
        let company_name: String
        let contact_name: String?
        let category: String
        let description: String?
        let logo_url: String?
        let communities: [Community]
        let request_count: Int?
        let new_request_count: Int?
        let project_count: Int?
    }
    struct Response: Decodable {
        let vendors: [Vendor]?
        let error: String?
    }
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var tab = "Home"
    @State private var vendors: [Vendor] = []
    @State private var selected: Vendor?
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        if let vendor = selected {
            VStack(spacing: 12) {
                Text("SUPPORT MODE · Read only").font(.caption.bold()).foregroundStyle(.orange)
                Text("Viewing \(vendor.company_name)").font(.headline).foregroundStyle(.white)
                HStack {
                    Button("Switch Vendor") { selected = nil; tab = "Home" }
                    Spacer()
                    Button("Return to Aspen") { dismiss() }
                }.tint(.cyan)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(["Home", "Events", "Jobs Submitted", "Service Requests", "Account"], id: \.self) { item in
                            Button(item) { tab = item }.buttonStyle(.bordered).tint(tab == item ? .cyan : .gray)
                        }
                    }
                }
                ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Vendor preview · Read only").foregroundStyle(.cyan)
                    Text(vendor.company_name).font(.largeTitle.bold()).foregroundStyle(.white)
                    if let raw = vendor.logo_url, let url = URL(string: raw) {
                        AsyncImage(url: url) { image in
                            image.resizable().scaledToFit()
                        } placeholder: { ProgressView() }
                        .frame(maxHeight: 180)
                    }
                    if tab == "Home" {
                        Text("Clubhouse Links").font(.title.bold()).foregroundStyle(.white)
                        Text(vendor.description ?? "").foregroundStyle(.white.opacity(0.8))
                        info("New service requests", String(vendor.new_request_count ?? 0))
                        info("Completed projects", String(vendor.project_count ?? 0))
                    } else if tab == "Events" {
                        Text("Community Events").font(.title2.bold()).foregroundStyle(.white)
                        Text("Community partnerships").foregroundStyle(.cyan)
                        ForEach(vendor.communities) { community in
                            info(community.name, [community.city, community.state].compactMap { $0 }.joined(separator: ", "))
                        }
                        Text("Live event details are not available in this support preview.").foregroundStyle(.white.opacity(0.7))
                    } else if tab == "Jobs Submitted" {
                        Text("Jobs Submitted").font(.title2.bold()).foregroundStyle(.white)
                        info("Approved completed projects", String(vendor.project_count ?? 0))
                        Text("Customer details and editing are disabled in this preview.").foregroundStyle(.white.opacity(0.7))
                    } else if tab == "Service Requests" {
                        Text("Service Requests").font(.title2.bold()).foregroundStyle(.white)
                        info("Total requests", String(vendor.request_count ?? 0))
                        info("New requests", String(vendor.new_request_count ?? 0))
                        Text("Customer details and request actions are disabled in this preview.").foregroundStyle(.white.opacity(0.7))
                    } else {
                    Text("Account Info").font(.title2.bold()).foregroundStyle(.white)
                    info("Account Type", "Vendor")
                    info("Vendor ID", String(vendor.id))
                    info("Company", vendor.company_name)
                    info("Contact Name", vendor.contact_name ?? "Not set")
                    info("Service", vendor.category.replacingOccurrences(of: "_", with: " ").capitalized)
                    Text("Your Community Partnerships").font(.title2.bold()).foregroundStyle(.white)
                    if vendor.communities.isEmpty { Text("No active community partnerships.").foregroundStyle(.white) }
                    ForEach(vendor.communities) { community in
                        info(community.name, [community.city, community.state].compactMap { $0 }.joined(separator: ", "))
                    }
                    }
                }.padding().background(.white.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 20))
            }
            }
        } else {
            Text("Search for a vendor to preview their account.").foregroundStyle(.white.opacity(0.8))
            TextField("Company, contact name, phone or ID", text: $query).textFieldStyle(.roundedBorder)
            Button("Search vendors") { Task { await search() } }.buttonStyle(.borderedProminent).tint(.cyan).disabled(busy || query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2)
            if busy { ProgressView().tint(.cyan) }
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            ScrollView {
                ForEach(vendors) { vendor in
                    Button {
                        tab = "Home"; selected = vendor
                    } label: {
                        VStack(alignment: .leading) {
                            Text(vendor.company_name).font(.headline)
                            Text("Vendor ID: \(vendor.id) · \(vendor.communities.count) partnerships").font(.caption)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding()
                    }.buttonStyle(.bordered).tint(.cyan)
                }
            }
        }
    }
    private func info(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(.cyan); Spacer(); Text(value).foregroundStyle(.white) }
    }
    @MainActor private func search() async {
        guard let device = SupportResidentAPI.shared.storedDeviceToken,
              let url = URL(string: "https://crm-function-app-5d4de511071d.herokuapp.com/server/resident_function/api/vendors/35/support-vendors/search") else {
            error = "Authorized support device required."; return
        }
        busy = true; error = ""; vendors = []
        defer { busy = false }
        do {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["device_token": device, "search": query])
            let (data, response) = try await URLSession.shared.data(for: request)
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                error = decoded.error ?? "Vendor preview unavailable."; return
            }
            vendors = decoded.vendors ?? []
            if vendors.isEmpty { error = "No vendors matched that search." }
        } catch { self.error = "Unable to load vendor previews." }
    }
}
