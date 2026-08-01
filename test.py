import json
import requests


ENDPOINT = "https://www.lesswrong.com/api/streamGraphql"
POST_ID = "eW7knx6zPSKzFc8iK"


POST_QUERY = """
query PostsPageWrapper($documentId: String) {
  post(input: {selector: {documentId: $documentId}}, allowNull: true) {
    result {
      _id
      title
      slug
      url
      postedAt
      baseScore
      voteCount
      commentCount
      contents {
        _id
        html
        plaintextDescription
        wordCount
      }
      user {
        _id
        displayName
        slug
      }
    }
  }
}
"""


def query_lesswrong(post_id: str):
    payload = [
        {
            "operationName": "PostsPageWrapper",
            "variables": {
                "documentId": post_id
            },
            "query": POST_QUERY
        }
    ]

    headers = {
        "Accept": "application/json",
        "Content-Type": "application/json; charset=utf-8",
        "Origin": "https://www.lesswrong.com",
        "Referer": f"https://www.lesswrong.com/posts/{post_id}",
        "request-origin-path": f"/posts/{post_id}",
        "x-apollo-operation-name": "PostsPageWrapper",
        "User-Agent": (
            "Mozilla/5.0 (X11; Linux x86_64; rv:150.0) "
            "Gecko/20100101 Firefox/150.0"
        ),
    }

    response = requests.post(
        ENDPOINT,
        headers=headers,
        json=payload,
        timeout=30,
    )

    # print("STATUS:", response.status_code)
    # print("CONTENT-TYPE:", response.headers.get("content-type"))
    # print("BODY PREVIEW:")
    # print(repr(response.text))
    # print()

    response.raise_for_status()

    try:
        return response.json()
    except requests.exceptions.JSONDecodeError:
        raise RuntimeError(
            "LessWrong did not return JSON. Check the BODY PREVIEW printed above."
        )


if __name__ == "__main__":
    data = query_lesswrong(POST_ID)

    print(json.dumps(data, indent=2))
    

