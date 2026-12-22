import Foundation
import WebKit

/// A manager class for handling file transfer operations.
///
/// The `IONFLTRManager` class provides methods to manage file downloads and uploads, including
/// preparing, validating, and executing file transfer operations. It integrates with validators,
/// file helpers, and URL request helpers to ensure smooth and reliable file transfers.
public class IONFLTRManager: NSObject {
    
    private let inputsValidator: IONFLTRInputsValidator
    private let fileHelper: IONFLTRFileHelper
    private let urlRequestHelper: IONFLTRURLRequestHelper
    
    /// Initializes a new instance of `IONFLTRManager`.
    ///
    /// - Parameters:
    ///   - inputsValidator: An instance of `IONFLTRInputsValidator` for validating inputs.
    ///   - fileHelper: An instance of `IONFLTRFileHelper` for file-related operations.
    ///   - urlRequestHelper: An instance of `IONFLTRURLRequestHelper` for configuring URL requests.
    init(
        inputsValidator: IONFLTRInputsValidator = .init(),
        fileHelper: IONFLTRFileHelper = .init(),
        urlRequestHelper: IONFLTRURLRequestHelper = .init()
    ) {
        self.inputsValidator = inputsValidator
        self.fileHelper = fileHelper
        self.urlRequestHelper = urlRequestHelper
    }
    
    override public init() {
        self.inputsValidator = IONFLTRInputsValidator()
        self.fileHelper = IONFLTRFileHelper()
        self.urlRequestHelper = IONFLTRURLRequestHelper()
    }
    
    /// Downloads a file from the specified server URL to a local file URL.
    ///
    /// - Parameters:
    ///   - serverURL: The server `URL` from which the file will be downloaded.
    ///   - fileURL: The local file `URL` where the downloaded file will be saved.
    ///   - httpOptions: An instance of `IONFLTRHttpOptions` containing HTTP configuration options.
    ///   - webView: The web view whose cookies the requests send, and which keeps the cookies the responses set.
    ///     The transfer then starts once its cookies are read.
    /// - Returns: An `IONFLTRPublisher` instance for tracking the download progress and completion.
    /// - Throws: An error if the download preparation or execution fails.
    public func downloadFile(
        fromServerURL serverURL: URL,
        toFileURL fileURL: URL,
        withHttpOptions httpOptions: IONFLTRHttpOptions,
        webView: WKWebView? = nil
    ) throws -> IONFLTRPublisher {
        do {
            let request = try prepareForDownload(serverURL: serverURL, fileURL: fileURL, httpOptions: httpOptions)
            let publisher = IONFLTRPublisher()
            let delegate = IONFLTRDownloadDelegate(
                publisher: publisher,
                destinationURL: fileURL,
                disableRedirects: httpOptions.disableRedirects
            )
            start(delegate: delegate, publisher: publisher, webView: webView) { $0.downloadTask(with: request) }
            return publisher
        } catch {
            throw mapErrorToIONFLTRException(error)
        }
    }
    
    /// Uploads a file from a local file URL to the specified server URL.
    ///
    /// - Parameters:
    ///   - fileURL: The local file `URL` to be uploaded.
    ///   - serverURL: The server `URL` to which the file will be uploaded.
    ///   - uploadOptions: An instance of `IONFLTRUploadOptions` containing upload-specific options.
    ///   - httpOptions: An instance of `IONFLTRHttpOptions` containing HTTP configuration options.
    ///   - webView: The web view whose cookies the requests send, and which keeps the cookies the responses set.
    ///     The transfer then starts once its cookies are read.
    /// - Returns: An `IONFLTRPublisher` instance for tracking the upload progress and completion.
    /// - Throws: An error if the upload preparation or execution fails.
    public func uploadFile(
        fromFileURL fileURL: URL,
        toServerURL serverURL: URL,
        withUploadOptions uploadOptions: IONFLTRUploadOptions,
        andHttpOptions httpOptions: IONFLTRHttpOptions,
        webView: WKWebView? = nil
    ) throws -> IONFLTRPublisher {
        do {
            let (request, uploadFileURL) = try prepareForUpload(
                fileURL: fileURL,
                serverURL: serverURL,
                uploadOptions: uploadOptions,
                httpOptions: httpOptions
            )
            let publisher = IONFLTRPublisher()
            let delegate = IONFLTRUploadDelegate(
                publisher: publisher,
                disableRedirects: httpOptions.disableRedirects,
                fileURL: fileURL
            )
            start(delegate: delegate, publisher: publisher, webView: webView) { session in
                uploadOptions.chunkedMode
                    ? session.uploadTask(withStreamedRequest: request)
                    : session.uploadTask(with: request, fromFile: uploadFileURL)
            }
            return publisher
        } catch {
            throw mapErrorToIONFLTRException(error)
        }
    }
    
    /// Creates the session and starts its task. With a web view, the transfer uses its own copy of the cookies
    /// (see `IONFLTRTransferCookies`), and copies back the ones the responses changed before it finishes.
    private func start(
        delegate: URLSessionDelegate,
        publisher: IONFLTRPublisher,
        webView: WKWebView?,
        task: @escaping (URLSession) -> URLSessionTask
    ) {
        let run = { (configuration: URLSessionConfiguration) in
            let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
            task(session).resume()
            // Releases the session and its delegate once the task is done
            session.finishTasksAndInvalidate()
        }
        guard let webView else {
            return run(.default)
        }
        Task { @MainActor in
            let cookies = IONFLTRTransferCookies(webViewStore: webView.configuration.websiteDataStore.httpCookieStore)
            await cookies.load()
            publisher.beforeFinishing = { finish in
                // Called on the session's delegate queue: the final event goes out there too, like without a web view
                cookies.save(thenOn: OperationQueue.current ?? .main, finish)
            }
            let configuration = URLSessionConfiguration.default
            configuration.httpCookieStorage = cookies.storage
            run(configuration)
        }
    }

    /// Prepares for a file download operation by validating inputs and creating necessary directories.
    ///
    /// - Parameters:
    ///   - serverURL: The server `URL` from which the file will be downloaded.
    ///   - fileURL: The local file `URL` where the downloaded file will be saved.
    ///   - httpOptions: An instance of `IONFLTRHttpOptions` containing HTTP configuration options.
    /// - Returns: A configured `URLRequest` for the download operation.
    /// - Throws: An error if validation or directory creation fails.
    private func prepareForDownload(serverURL: URL, fileURL: URL, httpOptions: IONFLTRHttpOptions) throws -> URLRequest {
        let updatedFileURL = fileHelper.removeDuplicateSlashes(for: fileURL)
        try inputsValidator.validateTransferInputs(serverURL: serverURL, fileURL: updatedFileURL)
        try fileHelper.createParentDirectories(for: updatedFileURL)
        return try urlRequestHelper.setupRequest(serverURL: serverURL, httpOptions: httpOptions)
    }

    /// Prepares for a file upload operation by validating inputs and configuring the upload request.
    ///
    /// - Parameters:
    ///   - fileURL: The local file `URL` to be uploaded.
    ///   - serverURL: The server `URL` to which the file will be uploaded.
    ///   - uploadOptions: An instance of `IONFLTRUploadOptions` containing upload-specific options.
    ///   - httpOptions: An instance of `IONFLTRHttpOptions` containing HTTP configuration options.
    /// - Returns: A tuple containing the configured `URLRequest` and the file `URL` to be uploaded.
    /// - Throws: An error if validation or request configuration fails.
    private func prepareForUpload(
        fileURL: URL,
        serverURL: URL,
        uploadOptions: IONFLTRUploadOptions,
        httpOptions: IONFLTRHttpOptions
    ) throws -> (URLRequest, URL) {
        let updatedFileURL = fileHelper.removeDuplicateSlashes(for: fileURL)
        try inputsValidator.validateTransferInputs(serverURL: serverURL, fileURL: updatedFileURL)
        
        guard FileManager.default.fileExists(atPath: updatedFileURL.path) else {
            throw IONFLTRException.fileDoesNotExist(cause: nil)
        }
        
        let request = try urlRequestHelper.setupRequest(serverURL: serverURL, httpOptions: httpOptions)
        return try urlRequestHelper.configureRequestForUpload(
            request: request,
            httpOptions: httpOptions,
            uploadOptions: uploadOptions,
            fileURL: updatedFileURL,
            fileHelper: fileHelper
        )
    }
}
