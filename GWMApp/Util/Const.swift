import Foundation

enum C {
    static let gAppBase = "https://gapp-api.gwmapp-h.com"
    static let gateBase = "https://gw-app-gateway.gwmapp-h.com"

    static let gAppId = "GWM-APP-ANDROID-1100018"
    static let sourceApp = "GWM"
    static let sourceType = "ANDROID"
    static let sourceAppVer = "2.1.5"
    static let sourceAppCode = "2150"
    static let noteId = "145765423214576567716671"
    static let userAgent = "okhttp/4.2.2"

    static let secret32 = "E3*138%pb=GcflmhmsaA4WU^J-f&0Ofe"
    static let secret36 = "t8X_MybKFjp-Kg^mt99ALe-ArGzJE5mpCOra"
    static let gAppPassword1 = "Qin.1^0123456789abcdef0123456789abcdef0123456789abcdef012345cdef"

    static let btAppKey = "7863128529"
    static let btSecret = "21382b32fea1d5fa03813d806d2dd64f"
    static let btAppId = "097a7099af30d960"

    static let autoCKey = "ea49a50f914b8d38af1c84809d302683"
    static let autoApiKey = "dad377585f566b548c961a418dcec41a"

    static let pathSmsSend = "/api-guser/v5/user/login-sms/send"
    static let pathSmsLogin = "/api-guser/v5/user/sms-login"
    static let pathRefresh = "/api-guser/v5/token/refresh"
    static let pathVehicles = "/gcar/v1/app/android/vehicle/query-vehicle-list"
    static let pathAutoLogin = "/tsp/v1/proxy/navinfo/GW.M.APP_LOGIN"

    static let pathBtLogin = "/app-api/api/v1.0/userAuth/loginSSOAccount"
    static let pathBtStatus = "/app-api/api/v3.0/vehicle/getLastStatus"
    static let pathBtSend = "/app-api/api/v1.0/vehicle/T5/sendCmd"
    static let pathBtTimely = "/app-api/api/v3.0/vehicle/remote-ctrl/timely"
    static let pathBtResult = "/app-api/api/v1.0/vehicle/getRemoteCtrlResultT5"
}
