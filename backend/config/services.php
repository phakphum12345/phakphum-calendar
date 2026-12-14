<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Mailgun, Postmark, AWS and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'key' => env('POSTMARK_API_KEY'),
    ],

    'resend' => [
        'key' => env('RESEND_API_KEY'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'web_push' => [
        'vapid_public_key' => env('WEB_PUSH_VAPID_PUBLIC_KEY'),
        'vapid_private_key' => env('WEB_PUSH_VAPID_PRIVATE_KEY'),
        'vapid_subject' => env('WEB_PUSH_VAPID_SUBJECT'),
        'max_attempts' => (int) env('WEB_PUSH_MAX_ATTEMPTS', 8),
    ],

    'google' => [
        'allowed_client_ids' => array_values(array_filter(array_map(
            'trim',
            explode(',', (string) env('GOOGLE_ALLOWED_CLIENT_IDS', env('GOOGLE_SERVER_CLIENT_ID', ''))),
        ))),
        'certs_url' => env('GOOGLE_CERTS_URL', 'https://www.googleapis.com/oauth2/v1/certs'),
        'userinfo_url' => env('GOOGLE_USERINFO_URL', 'https://openidconnect.googleapis.com/v1/userinfo'),
    ],

    'roster_analyzer' => [
        'url' => env('ROSTER_ANALYZER_URL'),
        'token' => env('ROSTER_ANALYZER_INTERNAL_TOKEN'),
        'timeout' => (int) env('ROSTER_ANALYZER_TIMEOUT', 45),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

];
